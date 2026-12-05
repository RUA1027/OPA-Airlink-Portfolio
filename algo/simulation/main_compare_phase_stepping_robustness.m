function robustnessResult = main_compare_phase_stepping_robustness(cfg)
%MAIN_COMPARE_PHASE_STEPPING_ROBUSTNESS Compare 5PPS and FS-REV robustness.
%
%   result = main_compare_phase_stepping_robustness()
%   result = main_compare_phase_stepping_robustness(cfg)
%
% The experiment is intentionally narrow: paired 5PPS and FS-REV runs under
% phase-step error, measurement noise, quantization, and their combination.

if nargin < 1 || isempty(cfg)
    cfg = defaultConfig();
end
cfg = iEnsureRobustnessDefaults(cfg);

timestamp = char(datetime("now", "Format", "yyyyMMdd_HHmmss"));
outRoot = cfg.output.outputDir;
runDir = fullfile(outRoot, "fsrev_5pps_robustness_" + string(timestamp));
if ~exist(runDir, "dir")
    mkdir(runDir);
end

fprintf("=== FS-REV vs 5PPS robustness experiment ===\n");
fprintf("Output: %s\n", runDir);

compareCfg = cfg;
compareCfg.plot.showFigures = false;
compareCfg.output.printSummary = false;
compareCfg.output.exportMat = true;
compareCfg.output.exportCsv = true;
compareCfg.output.exportFigures = true;
compareCfg.output.outputDir = fullfile(runDir, "all_method_compare");
allMethodCompare = main_compare_calibration(compareCfg);

conditions = iBuildConditions(cfg);
rawRows = iRunConditions(cfg, conditions);
rawTable = struct2table(rawRows);

[baselineTable, commonQualityThreshold] = iBuildBaseline(rawTable, cfg.robustness.qualityThresholdRel);
rawTable = iAttachDerivedRunMetrics(rawTable, baselineTable, commonQualityThreshold);
mainResults = iBuildMainResults(rawTable);
statisticalTests = iBuildStatisticalTests(rawTable);

rawRunsPath = fullfile(runDir, "raw_runs.csv");
mainResultsPath = fullfile(runDir, "main_results.csv");
statsPath = fullfile(runDir, "statistical_tests.csv");
writetable(rawTable, rawRunsPath);
writetable(mainResults, mainResultsPath);
writetable(statisticalTests, statsPath);

figurePaths = strings(0, 1);
figurePaths(end + 1, 1) = iPlotPhaseStep(mainResults, baselineTable, runDir);
figurePaths(end + 1, 1) = iPlotNoiseQuantization(rawTable, runDir);
figurePaths(end + 1, 1) = iPlotEffectiveEfficiency(mainResults, runDir);

summaryPath = fullfile(runDir, "robustness_summary.txt");
iWriteSummary(summaryPath, mainResults, statisticalTests, commonQualityThreshold);

matPath = fullfile(runDir, "robustness_result.mat");
robustnessResult = struct();
robustnessResult.cfg = cfg;
robustnessResult.conditions = conditions;
robustnessResult.rawRuns = rawTable;
robustnessResult.mainResults = mainResults;
robustnessResult.statisticalTests = statisticalTests;
robustnessResult.allMethodCompare = allMethodCompare;
robustnessResult.output = struct( ...
    "outputDir", string(runDir), ...
    "rawRunsCsvPath", string(rawRunsPath), ...
    "mainResultsCsvPath", string(mainResultsPath), ...
    "statisticalTestsCsvPath", string(statsPath), ...
    "summaryPath", string(summaryPath), ...
    "figurePaths", figurePaths, ...
    "matPath", string(matPath));
save(matPath, "robustnessResult");

fprintf("Robustness outputs saved to: %s\n", runDir);

if nargout == 0
    clear robustnessResult;
end

end

function cfg = iEnsureRobustnessDefaults(cfg)
if ~isfield(cfg, 'robustness')
    cfg.robustness = struct();
end
if ~isfield(cfg.robustness, 'numRepeats')
    cfg.robustness.numRepeats = 20;
end
if ~isfield(cfg.robustness, 'phaseStepErrorLevels')
    cfg.robustness.phaseStepErrorLevels = [0, -0.01, 0.01, -0.02, 0.02, -0.05, 0.05, -0.10, 0.10];
end
if ~isfield(cfg.robustness, 'noiseLevels')
    cfg.robustness.noiseLevels = [0, 0.005, 0.01, 0.02];
end
if ~isfield(cfg.robustness, 'quantizationBits')
    cfg.robustness.quantizationBits = [8, 10, 12];
end
if ~isfield(cfg.robustness, 'qualityThresholdRel')
    cfg.robustness.qualityThresholdRel = 0.95;
end
if ~isfield(cfg, 'fsrev')
    cfg.fsrev = struct();
    cfg.fsrev.maxRounds = cfg.fivePps.maxRounds;
    cfg.fsrev.controlMin = cfg.sim.controlMin;
    cfg.fsrev.controlMax = cfg.sim.controlMax;
end
end

function conditions = iBuildConditions(cfg)
conditions = struct('errorType', {}, 'errorLevel', {}, 'phaseStepError', {}, ...
    'relativeNoiseStd', {}, 'quantizationBits', {}, 'enableMeasurementNoise', {}, ...
    'enableQuantization', {}, 'enableDacQuantization', {});

phaseLevels = cfg.robustness.phaseStepErrorLevels(:).';
for level = phaseLevels
    conditions(end + 1) = iCondition("phase_step_error", sprintf("%+.1f%%", 100 * level), ...
        level, 0, NaN, false, false, false);
end

noiseLevels = cfg.robustness.noiseLevels(:).';
for level = noiseLevels
    conditions(end + 1) = iCondition("measurement_noise", sprintf("noise=%.4g", level), ...
        0, level, NaN, level > 0, false, false);
end

quantBits = cfg.robustness.quantizationBits(:).';
for bits = quantBits
    conditions(end + 1) = iCondition("quantization", sprintf("bits=%d", bits), ...
        0, 0, bits, false, true, true);
end

positiveNoise = noiseLevels(noiseLevels > 0);
if isempty(positiveNoise)
    positiveNoise = noiseLevels;
end
for level = positiveNoise
    for bits = quantBits
        conditions(end + 1) = iCondition("noise_plus_quantization", ...
            sprintf("noise=%.4g;bits=%d", level, bits), 0, level, bits, ...
            level > 0, true, true);
    end
end
end

function condition = iCondition(errorType, errorLevel, phaseStepError, relativeNoiseStd, ...
        quantizationBits, enableMeasurementNoise, enableQuantization, enableDacQuantization)
condition = struct();
condition.errorType = string(errorType);
condition.errorLevel = string(errorLevel);
condition.phaseStepError = phaseStepError;
condition.relativeNoiseStd = relativeNoiseStd;
condition.quantizationBits = quantizationBits;
condition.enableMeasurementNoise = logical(enableMeasurementNoise);
condition.enableQuantization = logical(enableQuantization);
condition.enableDacQuantization = logical(enableDacQuantization);
end

function rawRows = iRunConditions(cfg, conditions)
numRepeats = cfg.robustness.numRepeats;
row = 0;
rawRows = repmat(iEmptyRunRow(), 1, numel(conditions) * numRepeats * 2);

for conditionIdx = 1:numel(conditions)
    condition = conditions(conditionIdx);
    fprintf("Condition %d/%d: %s %s\n", conditionIdx, numel(conditions), ...
        condition.errorType, condition.errorLevel);
    for repeatIdx = 1:numRepeats
        pairRows = iRunPairedRepeat(cfg, condition, conditionIdx, repeatIdx);
        for k = 1:numel(pairRows)
            row = row + 1;
            rawRows(row) = pairRows(k);
        end
    end
end

rawRows = rawRows(1:row);
end

function row = iEmptyRunRow()
row = struct();
row.errorType = "";
row.errorLevel = "";
row.phaseStepError = NaN;
row.relativeNoiseStd = NaN;
row.quantizationBits = NaN;
row.repeatIndex = NaN;
row.algorithm = "";
row.targetIntensity = NaN;
row.smsrDb = NaN;
row.mainLobePowerRatio = NaN;
row.beamwidth3dBDeg = NaN;
row.evalCount = NaN;
row.runtimeSec = NaN;
row.roundEvalCountMean = NaN;
row.roundFailure = false;
row.quality_per_eval = NaN;
end

function rows = iRunPairedRepeat(baseCfg, condition, conditionIdx, repeatIdx)
runCfg = iApplyCondition(baseCfg, condition);
runCfg.general.seed = baseCfg.general.seed + 1000 * conditionIdx + repeatIdx;
runCfg.plot.showFigures = false;
runCfg.output.printSummary = false;
runCfg.output.exportMat = false;
runCfg.output.exportCsv = false;
runCfg.output.exportFigures = false;

stateNominal = initSimulationState(runCfg);
stateTrue = stateNominal;
stateTrue.phasePerU = stateNominal.phasePerU * (1 + condition.phaseStepError);
stateTrue.dac = runCfg.sim.dac;

maxRounds = max(runCfg.fivePps.maxRounds, runCfg.fsrev.maxRounds);
schedule = makeChannelSchedule(runCfg.channelOrder, stateNominal.numChannels, maxRounds, runCfg.general.seed);

cfg5pps = runCfg.fivePps;
cfg5pps.channelSchedule = schedule(1:cfg5pps.maxRounds, :);
cfg5pps.truthState = stateTrue;

cfgFsrev = runCfg.fsrev;
cfgFsrev.channelSchedule = schedule(1:cfgFsrev.maxRounds, :);
cfgFsrev.truthState = stateTrue;

measureSeed = baseCfg.general.seed + 100000 + 1000 * conditionIdx + repeatIdx;
measureFn5pps = makeMeasureFunction(stateTrue, runCfg, measureSeed);
measureFnFsrev = makeMeasureFunction(stateTrue, runCfg, measureSeed);

tStart = tic;
fivePps = run5pps(stateNominal, cfg5pps, measureFn5pps);
fivePps.runtimeSec = toc(tStart);

tStart = tic;
fsrev = runFsrev(stateNominal, cfgFsrev, measureFnFsrev);
fsrev.runtimeSec = toc(tStart);

rows = [iRunRow(condition, repeatIdx, "5PPS", fivePps), ...
        iRunRow(condition, repeatIdx, "FS-REV", fsrev)];
end

function runCfg = iApplyCondition(baseCfg, condition)
runCfg = baseCfg;

runCfg.measurement.enableNoise = condition.enableMeasurementNoise;
runCfg.measurement.relativeNoiseStd = condition.relativeNoiseStd;
runCfg.measurement.enableQuantization = condition.enableQuantization;
if condition.enableQuantization && isfinite(condition.quantizationBits)
    runCfg.measurement.quantizationBits = condition.quantizationBits;
end

runCfg.sim.dac.enable = condition.enableDacQuantization;
runCfg.sim.dac.driverNoiseStd = 0;
if condition.enableDacQuantization && isfinite(condition.quantizationBits)
    runCfg.sim.dac.bits = condition.quantizationBits;
end
end

function row = iRunRow(condition, repeatIdx, algorithm, result)
row = iEmptyRunRow();
row.errorType = condition.errorType;
row.errorLevel = condition.errorLevel;
row.phaseStepError = condition.phaseStepError;
row.relativeNoiseStd = condition.relativeNoiseStd;
row.quantizationBits = condition.quantizationBits;
row.repeatIndex = repeatIdx;
row.algorithm = string(algorithm);
row.targetIntensity = result.targetIntensity;
row.smsrDb = result.metrics.smsrDb;
row.mainLobePowerRatio = result.metrics.mainLobePowerRatio;
row.beamwidth3dBDeg = result.metrics.beamwidth3dBDeg;
row.evalCount = result.evalCount;
row.runtimeSec = result.runtimeSec;
row.roundEvalCountMean = mean(result.roundEvalCount);
row.roundFailure = any(~result.roundAccepted);
row.quality_per_eval = result.targetIntensity / max(result.evalCount, 1);
end

function [baselineTable, commonQualityThreshold] = iBuildBaseline(rawTable, qualityThresholdRel)
algorithms = unique(rawTable.algorithm, 'stable');
targetIntensityMean = NaN(numel(algorithms), 1);
for idx = 1:numel(algorithms)
    mask = rawTable.algorithm == algorithms(idx) & ...
        rawTable.errorType == "phase_step_error" & rawTable.phaseStepError == 0;
    targetIntensityMean(idx) = iMeanFinite(rawTable.targetIntensity(mask));
end
commonQualityThreshold = qualityThresholdRel * min(targetIntensityMean);
baselineTable = table(algorithms, targetIntensityMean, ...
    repmat(commonQualityThreshold, numel(algorithms), 1), ...
    'VariableNames', {'algorithm', 'targetIntensityMean', 'commonQualityThreshold'});
end

function rawTable = iAttachDerivedRunMetrics(rawTable, baselineTable, commonQualityThreshold)
rawTable.robust_success = rawTable.targetIntensity >= commonQualityThreshold;
rawTable.degradationRel = NaN(height(rawTable), 1);

for idx = 1:height(baselineTable)
    alg = baselineTable.algorithm(idx);
    mask = rawTable.algorithm == alg;
    baseline = baselineTable.targetIntensityMean(idx);
    rawTable.degradationRel(mask) = max(0, 1 - rawTable.targetIntensity(mask) ./ baseline);
end
end

function mainResults = iBuildMainResults(rawTable)
groupKey = rawTable.errorType + "|" + rawTable.errorLevel + "|" + rawTable.algorithm;
keys = unique(groupKey, 'stable');
n = numel(keys);

errorType = strings(n, 1);
errorLevel = strings(n, 1);
phaseStepError = NaN(n, 1);
relativeNoiseStd = NaN(n, 1);
quantizationBits = NaN(n, 1);
algorithm = strings(n, 1);
targetIntensity_mean = NaN(n, 1);
targetIntensity_std = NaN(n, 1);
targetIntensity_median = NaN(n, 1);
smsrDb_mean = NaN(n, 1);
smsrDb_std = NaN(n, 1);
beamwidth_mean = NaN(n, 1);
beamwidth_std = NaN(n, 1);
mainLobePowerRatio_mean = NaN(n, 1);
evalCount_mean = NaN(n, 1);
runtimeSec_mean = NaN(n, 1);
roundEvalCount_mean = NaN(n, 1);
quality_per_eval = NaN(n, 1);
success_rate = NaN(n, 1);
failure_count = NaN(n, 1);
degradationRel_mean = NaN(n, 1);

for idx = 1:n
    mask = groupKey == keys(idx);
    first = find(mask, 1, 'first');
    errorType(idx) = rawTable.errorType(first);
    errorLevel(idx) = rawTable.errorLevel(first);
    phaseStepError(idx) = rawTable.phaseStepError(first);
    relativeNoiseStd(idx) = rawTable.relativeNoiseStd(first);
    quantizationBits(idx) = rawTable.quantizationBits(first);
    algorithm(idx) = rawTable.algorithm(first);

    targetIntensity_mean(idx) = iMeanFinite(rawTable.targetIntensity(mask));
    targetIntensity_std(idx) = iStdFinite(rawTable.targetIntensity(mask));
    targetIntensity_median(idx) = iMedianFinite(rawTable.targetIntensity(mask));
    smsrDb_mean(idx) = iMeanFinite(rawTable.smsrDb(mask));
    smsrDb_std(idx) = iStdFinite(rawTable.smsrDb(mask));
    beamwidth_mean(idx) = iMeanFinite(rawTable.beamwidth3dBDeg(mask));
    beamwidth_std(idx) = iStdFinite(rawTable.beamwidth3dBDeg(mask));
    mainLobePowerRatio_mean(idx) = iMeanFinite(rawTable.mainLobePowerRatio(mask));
    evalCount_mean(idx) = iMeanFinite(rawTable.evalCount(mask));
    runtimeSec_mean(idx) = iMeanFinite(rawTable.runtimeSec(mask));
    roundEvalCount_mean(idx) = iMeanFinite(rawTable.roundEvalCountMean(mask));
    quality_per_eval(idx) = iMeanFinite(rawTable.quality_per_eval(mask));
    success_rate(idx) = mean(rawTable.robust_success(mask));
    failure_count(idx) = sum(~rawTable.robust_success(mask) | rawTable.roundFailure(mask));
    degradationRel_mean(idx) = iMeanFinite(rawTable.degradationRel(mask));
end

mainResults = table(errorType, errorLevel, phaseStepError, relativeNoiseStd, ...
    quantizationBits, algorithm, targetIntensity_mean, targetIntensity_std, ...
    targetIntensity_median, smsrDb_mean, smsrDb_std, beamwidth_mean, ...
    beamwidth_std, mainLobePowerRatio_mean, evalCount_mean, runtimeSec_mean, ...
    roundEvalCount_mean, quality_per_eval, success_rate, failure_count, ...
    degradationRel_mean);
end

function statisticalTests = iBuildStatisticalTests(rawTable)
conditionKey = rawTable.errorType + "|" + rawTable.errorLevel;
conditions = unique(conditionKey, 'stable');
metrics = ["targetIntensity", "smsrDb", "quality_per_eval"];

rows = repmat(struct('errorType', "", 'errorLevel', "", 'metric', "", ...
    'algorithmA', "5PPS", 'algorithmB', "FS-REV", 'meanDiff_B_minus_A', NaN, ...
    'pairedTtestPValue', NaN, 'wilcoxonPValue', NaN, 'cohenDz', NaN, ...
    'pairedN', NaN), 1, numel(conditions) * numel(metrics));
rowIdx = 0;

for c = 1:numel(conditions)
    condMask = conditionKey == conditions(c);
    first = find(condMask, 1, 'first');
    for m = 1:numel(metrics)
        rowIdx = rowIdx + 1;
        rows(rowIdx).errorType = rawTable.errorType(first);
        rows(rowIdx).errorLevel = rawTable.errorLevel(first);
        rows(rowIdx).metric = metrics(m);

        [x, y] = iPairedMetric(rawTable(condMask, :), metrics(m));
        diffVals = y - x;
        diffVals = diffVals(isfinite(diffVals));
        rows(rowIdx).pairedN = numel(diffVals);
        rows(rowIdx).meanDiff_B_minus_A = iMeanFinite(diffVals);
        rows(rowIdx).cohenDz = iCohenDz(diffVals);
        rows(rowIdx).pairedTtestPValue = iPairedTtestPValue(x, y);
        rows(rowIdx).wilcoxonPValue = iWilcoxonPValue(x, y);
    end
end

statisticalTests = struct2table(rows);
end

function [x, y] = iPairedMetric(T, metricName)
rep5 = T.repeatIndex(T.algorithm == "5PPS");
repF = T.repeatIndex(T.algorithm == "FS-REV");
repeats = intersect(rep5, repF);
x = NaN(numel(repeats), 1);
y = NaN(numel(repeats), 1);
for idx = 1:numel(repeats)
    r = repeats(idx);
    mask5 = T.algorithm == "5PPS" & T.repeatIndex == r;
    maskF = T.algorithm == "FS-REV" & T.repeatIndex == r;
    x(idx) = T.(metricName)(find(mask5, 1, 'first'));
    y(idx) = T.(metricName)(find(maskF, 1, 'first'));
end
valid = isfinite(x) & isfinite(y);
x = x(valid);
y = y(valid);
end

function p = iPairedTtestPValue(x, y)
p = NaN;
if numel(x) < 2 || exist('ttest', 'file') ~= 2
    return;
end
try
    [~, p] = ttest(y, x);
catch
    p = NaN;
end
end

function p = iWilcoxonPValue(x, y)
p = NaN;
if numel(x) < 2 || exist('signrank', 'file') ~= 2
    return;
end
try
    p = signrank(y, x);
catch
    p = NaN;
end
end

function dz = iCohenDz(diffVals)
diffVals = diffVals(isfinite(diffVals));
if numel(diffVals) < 2 || std(diffVals) == 0
    dz = NaN;
else
    dz = mean(diffVals) / std(diffVals);
end
end

function figPath = iPlotPhaseStep(mainResults, baselineTable, runDir)
figPath = fullfile(runDir, "phase_step_error_performance.png");
phaseRows = mainResults(mainResults.errorType == "phase_step_error", :);
algorithms = ["5PPS", "FS-REV"];
colors = [0.80,0.50,0.00; 0.45,0.18,0.12];

fig = figure("Name", "Phase Step Error Robustness", "Color", "w", "Visible", "off");
tiledlayout(3, 1, "TileSpacing", "compact", "Padding", "compact");

for panel = 1:3
    nexttile;
    for a = 1:numel(algorithms)
        alg = algorithms(a);
        rows = phaseRows(phaseRows.algorithm == alg, :);
        [levels, order] = sort(rows.phaseStepError);
        rows = rows(order, :);
        switch panel
            case 1
                baseline = baselineTable.targetIntensityMean(baselineTable.algorithm == alg);
                y = rows.targetIntensity_mean ./ baseline;
                e = rows.targetIntensity_std ./ baseline;
                yLabel = "Normalized target intensity";
            case 2
                y = rows.smsrDb_mean;
                e = rows.smsrDb_std;
                yLabel = "SMSR (dB)";
            otherwise
                y = rows.quality_per_eval;
                e = zeros(size(y));
                yLabel = "Quality per eval";
        end
        errorbar(100 * levels, y, e, "-o", "LineWidth", 1.4, ...
            "Color", colors(a, :), "MarkerFaceColor", colors(a, :)); hold on;
    end
    grid on;
    xlabel("Phase-step error (%)");
    ylabel(yLabel);
    legend(algorithms, "Location", "best");
end
saveas(fig, figPath);
close(fig);
figPath = string(figPath);
end

function figPath = iPlotNoiseQuantization(rawTable, runDir)
figPath = fullfile(runDir, "noise_quantization_boxplot.png");
fig = figure("Name", "Noise and Quantization Robustness", "Color", "w", "Visible", "off");
tiledlayout(1, 3, "TileSpacing", "compact", "Padding", "compact");
types = ["measurement_noise", "quantization", "noise_plus_quantization"];
titles = ["Measurement noise", "Quantization", "Noise + quantization"];

for idx = 1:numel(types)
    nexttile;
    rows = rawTable(rawTable.errorType == types(idx), :);
    labels = categorical(rows.errorLevel);
    alg = categorical(rows.algorithm);
    if exist('boxchart', 'file') == 2
        boxchart(labels, rows.targetIntensity, "GroupByColor", alg);
    elseif exist('boxplot', 'file') == 2
        boxplot(rows.targetIntensity, {char(labels), char(alg)});
    else
        iPlotGroupedMeanStd(rows);
    end
    grid on;
    title(titles(idx));
    xlabel("Condition");
    ylabel("Target intensity");
end
saveas(fig, figPath);
close(fig);
figPath = string(figPath);
end

function iPlotGroupedMeanStd(rows)
conditions = unique(rows.errorLevel, 'stable');
algorithms = ["5PPS", "FS-REV"];
colors = [0.80,0.50,0.00; 0.45,0.18,0.12];
for c = 1:numel(conditions)
    for a = 1:numel(algorithms)
        mask = rows.errorLevel == conditions(c) & rows.algorithm == algorithms(a);
        x = c + (a - 1.5) * 0.18;
        y = iMeanFinite(rows.targetIntensity(mask));
        e = iStdFinite(rows.targetIntensity(mask));
        errorbar(x, y, e, "o", "Color", colors(a, :), ...
            "MarkerFaceColor", colors(a, :)); hold on;
    end
end
set(gca, "XTick", 1:numel(conditions), "XTickLabel", cellstr(conditions));
legend(algorithms, "Location", "best");
end

function figPath = iPlotEffectiveEfficiency(mainResults, runDir)
figPath = fullfile(runDir, "effective_efficiency.png");
types = unique(mainResults.errorType, 'stable');
algorithms = ["5PPS", "FS-REV"];
qpe = NaN(numel(types), numel(algorithms));
success = NaN(numel(types), numel(algorithms));

for t = 1:numel(types)
    for a = 1:numel(algorithms)
        mask = mainResults.errorType == types(t) & mainResults.algorithm == algorithms(a);
        qpe(t, a) = iMeanFinite(mainResults.quality_per_eval(mask));
        success(t, a) = iMeanFinite(mainResults.success_rate(mask));
    end
end

fig = figure("Name", "Effective Efficiency", "Color", "w", "Visible", "off");
tiledlayout(1, 2, "TileSpacing", "compact", "Padding", "compact");
nexttile;
bar(categorical(types), qpe);
grid on;
ylabel("Mean quality per eval");
legend(algorithms, "Location", "best");
title("Effective efficiency");
nexttile;
bar(categorical(types), success);
grid on;
ylim([0, 1]);
ylabel("Robust success rate");
legend(algorithms, "Location", "best");
title("Success under common threshold");
saveas(fig, figPath);
close(fig);
figPath = string(figPath);
end

function iWriteSummary(summaryPath, mainResults, statisticalTests, commonQualityThreshold)
fid = fopen(summaryPath, 'w', 'n', 'UTF-8');
if fid < 0
    error('opa_sim:robustness:CannotWriteSummary', 'Cannot open summary file: %s', summaryPath);
end
cleanup = onCleanup(@() fclose(fid));

fprintf(fid, "5PPS 与 FS-REV 鲁棒性仿真总结\n");
fprintf(fid, "================================\n\n");
fprintf(fid, "共同成功阈值: targetIntensity >= %.6g\n\n", commonQualityThreshold);

idealRows = mainResults(mainResults.errorType == "phase_step_error" & mainResults.phaseStepError == 0, :);
fprintf(fid, "1. 纯理想条件下\n");
iWriteTwoAlgorithmComparison(fid, idealRows, "targetIntensity_mean");

phaseRows = mainResults(mainResults.errorType == "phase_step_error" & mainResults.phaseStepError ~= 0, :);
fprintf(fid, "\n2. 步进误差条件下\n");
iWriteRobustnessBlock(fid, phaseRows);

noiseRows = mainResults(mainResults.errorType == "measurement_noise", :);
fprintf(fid, "\n3. 噪声条件下\n");
iWriteRobustnessBlock(fid, noiseRows);

quantRows = mainResults(mainResults.errorType == "quantization", :);
fprintf(fid, "\n4. 量化条件下\n");
iWriteRobustnessBlock(fid, quantRows);

combinedRows = mainResults(mainResults.errorType == "noise_plus_quantization", :);
fprintf(fid, "\n5. 噪声 + 量化叠加条件下\n");
iWriteRobustnessBlock(fid, combinedRows);

fprintf(fid, "\n6. raw evalCount 与 effective efficiency\n");
evalRows = mainResults(mainResults.errorType == "phase_step_error" & mainResults.phaseStepError == 0, :);
iWriteTwoAlgorithmComparison(fid, evalRows, "evalCount_mean");
iWriteTwoAlgorithmComparison(fid, mainResults, "quality_per_eval");

fprintf(fid, "\n7. 统计检验说明\n");
fprintf(fid, "统计表使用配对重复实验，差值定义为 FS-REV - 5PPS。正差值表示 FS-REV 在该指标上更高。\n");
if ~isempty(statisticalTests)
    keyStats = statisticalTests(statisticalTests.errorType == "phase_step_error" & ...
        statisticalTests.errorLevel == "+0.0%" & statisticalTests.metric == "targetIntensity", :);
    if ~isempty(keyStats)
        fprintf(fid, "理想 targetIntensity 配对 t-test p-value: %.4g, Cohen dz: %.4g\n", ...
            keyStats.pairedTtestPValue(1), keyStats.cohenDz(1));
    end
end
end

function iWriteTwoAlgorithmComparison(fid, rows, metricName)
if isempty(rows)
    fprintf(fid, "没有可用数据。\n");
    return;
end
algorithms = ["5PPS", "FS-REV"];
vals = NaN(1, numel(algorithms));
for a = 1:numel(algorithms)
    vals(a) = iMeanFinite(rows.(metricName)(rows.algorithm == algorithms(a)));
end
fprintf(fid, "%s: 5PPS = %.6g, FS-REV = %.6g。\n", metricName, vals(1), vals(2));
if all(isfinite(vals))
    if vals(2) > vals(1)
        fprintf(fid, "该指标上 FS-REV 更高。\n");
    elseif vals(1) > vals(2)
        fprintf(fid, "该指标上 5PPS 更高。\n");
    else
        fprintf(fid, "该指标上两者相同。\n");
    end
end
end

function iWriteRobustnessBlock(fid, rows)
if isempty(rows)
    fprintf(fid, "没有可用数据。\n");
    return;
end
algorithms = ["5PPS", "FS-REV"];
for a = 1:numel(algorithms)
    mask = rows.algorithm == algorithms(a);
    fprintf(fid, "%s: targetIntensity均值 %.6g, SMSR均值 %.4g dB, beamwidth均值 %.4g deg, 成功率 %.3f, 平均退化率 %.3f。\n", ...
        algorithms(a), iMeanFinite(rows.targetIntensity_mean(mask)), ...
        iMeanFinite(rows.smsrDb_mean(mask)), iMeanFinite(rows.beamwidth_mean(mask)), ...
        iMeanFinite(rows.success_rate(mask)), iMeanFinite(rows.degradationRel_mean(mask)));
end
success5 = iMeanFinite(rows.success_rate(rows.algorithm == "5PPS"));
successF = iMeanFinite(rows.success_rate(rows.algorithm == "FS-REV"));
deg5 = iMeanFinite(rows.degradationRel_mean(rows.algorithm == "5PPS"));
degF = iMeanFinite(rows.degradationRel_mean(rows.algorithm == "FS-REV"));
if isfinite(success5) && isfinite(successF) && successF > success5
    fprintf(fid, "按成功率看，FS-REV 更鲁棒。\n");
elseif isfinite(success5) && isfinite(successF) && success5 > successF
    fprintf(fid, "按成功率看，5PPS 更鲁棒。\n");
elseif isfinite(deg5) && isfinite(degF) && degF < deg5
    fprintf(fid, "成功率接近时，FS-REV 的平均退化更小。\n");
elseif isfinite(deg5) && isfinite(degF) && deg5 < degF
    fprintf(fid, "成功率接近时，5PPS 的平均退化更小。\n");
else
    fprintf(fid, "两者在该组条件下没有明显单边优势。\n");
end
end

function y = iMeanFinite(x)
x = x(isfinite(x));
if isempty(x)
    y = NaN;
else
    y = mean(x);
end
end

function y = iStdFinite(x)
x = x(isfinite(x));
if numel(x) < 2
    y = 0;
else
    y = std(x);
end
end

function y = iMedianFinite(x)
x = x(isfinite(x));
if isempty(x)
    y = NaN;
else
    y = median(x);
end
end
