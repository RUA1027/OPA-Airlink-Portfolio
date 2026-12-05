%TEST_FSREV_INTEGRATION Basic FS-REV runner and framework integration checks.

cfg = defaultConfig();
cfg.sim.numChannels = 8;
cfg.sim.thetaGridDeg = linspace(-10, 10, 401);
cfg.output.exportMat = false;
cfg.output.exportCsv = false;
cfg.output.exportFigures = false;
cfg.output.printSummary = false;
cfg.plot.showFigures = false;

assert(isfield(cfg, 'fsrev'), 'defaultConfig must define cfg.fsrev.');
assert(cfg.fsrev.maxRounds == cfg.fivePps.maxRounds, ...
    'FS-REV and 5PPS must use the same default round count.');

state = initSimulationState(cfg);
cfg.fsrev.channelSchedule = makeChannelSchedule( ...
    cfg.channelOrder, state.numChannels, cfg.fsrev.maxRounds, cfg.general.seed);
measureFn = makeMeasureFunction(state, cfg, cfg.general.seed);
fsrev = runFsrev(state, cfg.fsrev, measureFn);

assert(fsrev.method == "FS-REV", 'runFsrev must identify method as FS-REV.');
assert(fsrev.evalCount == 4 * state.numChannels * cfg.fsrev.maxRounds, ...
    'FS-REV must use exactly four objective evaluations per channel per round.');
assert(numel(fsrev.roundTargetIntensityTrue) == cfg.fsrev.maxRounds);
assert(numel(fsrev.roundEvalCount) == cfg.fsrev.maxRounds);
assert(numel(fsrev.roundAccepted) == cfg.fsrev.maxRounds);
assert(isfield(fsrev.metrics, 'smsrDb'));
assert(isfield(fsrev.metrics, 'beamwidth3dBDeg'));
assert(isfield(fsrev.metrics, 'mainLobePowerRatio'));

result = main_compare_calibration(cfg);
assert(isfield(result, 'fsrev'), 'main_compare_calibration must include result.fsrev.');
assert(result.fsrev.method == "FS-REV");

disp('test_fsrev_integration:PASS');
