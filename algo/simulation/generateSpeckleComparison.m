function speckleResult = generateSpeckleComparison(cfg)
%GENERATESPECKLECOMPARISON Generate unoptimized speckle vs optimized focused spot.
%
% Usage:
%   generateSpeckleComparison
%   result = generateSpeckleComparison(cfg)
%
% Generates a 2D pseudo-speckle image representing the CCD view before and
% after OPA phase calibration, using the 1D far-field simulation.

if nargin < 1 || isempty(cfg)
    cfg = defaultConfig();
end
if ~isfield(cfg, "plot"), cfg.plot = struct(); end
if ~isfield(cfg.plot, "showFigures"), cfg.plot.showFigures = true; end
if ~isfield(cfg, "output"), cfg.output = struct(); end
cfg.output.exportFigures = true;

state = initSimulationState(cfg);
measureFn = makeMeasureFunction(state, cfg, cfg.general.seed);

% --- Unoptimized state (random initial phases) ---
[thetaDeg, ~, initIntensity] = computeFarField(state.initialControlU, state);

% --- Run 5PPS to get optimized state ---
fivePpsResult = run5pps(state, cfg.fivePps, measureFn);
[~, ~, optIntensity] = computeFarField(fivePpsResult.controlU, state);

% --- Generate 2D speckle images ---
imageSize = 512;
speckleInit = iGenerate2DSpeckle(thetaDeg, initIntensity, cfg.general.seed, imageSize);
speckleOpt  = iGenerate2DSpeckle(thetaDeg, optIntensity, cfg.general.seed, imageSize);

% --- Plot ---
fig = figure("Name", "Speckle Pattern: Unoptimized vs Optimized", ...
    "Color", "w", "Position", [100, 100, 1200, 800]);

% 1D far-field comparison (top row)
subplot(2,3,1);
plot(thetaDeg, initIntensity / max(initIntensity), "b-", "LineWidth", 1.2);
grid on; xlabel("\theta (deg)"); ylabel("Normalized Intensity");
title("Far-field: Unoptimized (Random Phases)");

subplot(2,3,2);
plot(thetaDeg, optIntensity / max(optIntensity), "r-", "LineWidth", 1.2);
grid on; xlabel("\theta (deg)"); ylabel("Normalized Intensity");
title(sprintf("Far-field: Optimized (5PPS, target %.1f deg)", state.targetThetaDeg));

subplot(2,3,3);
initDb = 10*log10(max(initIntensity/max(initIntensity), 1e-6));
optDb = 10*log10(max(optIntensity/max(optIntensity), 1e-6));
plot(thetaDeg, initDb, "b-", "LineWidth", 1.2); hold on;
plot(thetaDeg, optDb, "r-", "LineWidth", 1.2);
grid on; xlabel("\theta (deg)"); ylabel("Intensity (dB)");
legend("Unoptimized", "Optimized", "Location", "best");
title("Far-field Comparison (dB)");
ylim([-40, 0]);

% 2D pseudo-speckle images (bottom row)
subplot(2,3,4);
imagesc(thetaDeg, 1:imageSize, speckleInit);
colormap(gca, hot); colorbar;
xlabel("\theta (deg)"); ylabel("y (pixel)");
title("CCD Speckle: Unoptimized");

subplot(2,3,5);
imagesc(thetaDeg, 1:imageSize, speckleOpt);
colormap(gca, hot); colorbar;
xlabel("\theta (deg)"); ylabel("y (pixel)");
title("CCD Speckle: Optimized (Single Focused Spot)");

subplot(2,3,6);
% Cross-section at center row
centerRow = round(imageSize/2);
plot(thetaDeg, speckleInit(centerRow, :) / max(speckleInit(centerRow, :)), "b-", "LineWidth", 1.2); hold on;
plot(thetaDeg, speckleOpt(centerRow, :) / max(speckleOpt(centerRow, :)), "r-", "LineWidth", 1.2);
grid on; xlabel("\theta (deg)"); ylabel("Normalized Intensity");
legend("Unoptimized", "Optimized", "Location", "best");
title("CCD Cross-section at Center Row");

% --- Export ---
outDir = fullfile(fileparts(mfilename("fullpath")), "simulation_outputs");
if ~exist(outDir, "dir"), mkdir(outDir); end
timestamp = char(datetime("now", "Format", "yyyyMMdd_HHmmss"));
runDir = fullfile(outDir, "speckle_" + string(timestamp));
mkdir(runDir);

saveas(fig, fullfile(runDir, "speckle_comparison.png"));
save(fullfile(runDir, "speckle_result.mat"), ...
    "thetaDeg", "initIntensity", "optIntensity", "speckleInit", "speckleOpt", "state", "cfg");

fprintf("Speckle comparison saved to: %s\n", runDir);

if nargout > 0
    speckleResult = struct();
    speckleResult.thetaDeg = thetaDeg;
    speckleResult.initIntensity = initIntensity;
    speckleResult.optIntensity = optIntensity;
    speckleResult.speckleInit = speckleInit;
    speckleResult.speckleOpt = speckleOpt;
    speckleResult.optimizedControlU = fivePpsResult.controlU;
    speckleResult.outputDir = runDir;
end

if ~cfg.plot.showFigures
    close(fig);
end

end

function speckle2D = iGenerate2DSpeckle(thetaDeg, intensity1D, baseSeed, imageSize)
% Generate a 2D pseudo-speckle image from 1D far-field intensity.
%
% Approach: Create a 2D field where each column (angle) has a complex
% amplitude proportional to sqrt(intensity). Add random phase variation
% along the vertical direction to simulate realistic speckle grain.

numAngles = numel(thetaDeg);
rng(baseSeed + 777, "twister");  % fixed seed for reproducibility

% Normalize intensity
normI = intensity1D / max(intensity1D);

% Create 2D field: each row gets random phase modulation
% This simulates the effect of random scatterers / multimode interference
% in the vertical direction before the CCD
phaseNoise = 2 * pi * rand(imageSize, 1);  % random phase per row
fieldAmplitude = sqrt(normI);              % 1 x numAngles

% Build 2D complex field
field2D = exp(1i * phaseNoise) * fieldAmplitude;

% Add local random phase variation to create realistic speckle grain
% (simulates sub-wavelength roughness in the vertical direction)
localPhase = 0.3 * pi * randn(imageSize, numAngles);  % Gaussian phase noise
field2D = field2D .* exp(1i * localPhase);

% Intensity image
speckle2D = abs(field2D).^2;

% Add small background noise floor (simulates CCD dark current / stray light)
bgNoise = 0.005 * rand(imageSize, numAngles);
speckle2D = speckle2D + bgNoise;

% Normalize
speckle2D = speckle2D / max(speckle2D(:));

end
