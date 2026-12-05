%TEST_FSREV_WANG2024_CONVENTION Verify FS-REV uses the Wang 2024 convention.

cfg = defaultConfig();
cfg.sim.numChannels = 2;
cfg.sim.thetaGridDeg = linspace(-10, 10, 201);
cfg.output.exportMat = false;
cfg.output.exportCsv = false;
cfg.output.exportFigures = false;
cfg.output.printSummary = false;
cfg.plot.showFigures = false;

state = initSimulationState(cfg);
deltaU = state.u2pi / 4;
u0 = state.u2pi / 4;
state.initialControlU = [u0, state.u2pi / 3];

cfg.fsrev.maxRounds = 1;
cfg.fsrev.channelSchedule = [1, 2];

global FSREV_WANG2024_SAMPLE_LOG;
FSREV_WANG2024_SAMPLE_LOG = [];
measureFn = @(controlU) iLoggedWang2024Measure(controlU);

runFsrev(state, cfg.fsrev, measureFn);

observed = FSREV_WANG2024_SAMPLE_LOG(1:4);
expected = u0 + (0:3) * deltaU;

assert(max(abs(observed - expected)) < 1e-10, ...
    'FS-REV first-channel samples must follow Wang 2024 u0 + [0,1,2,3] quarter-period convention.');

uStar = 0.10 * state.u2pi;
state.initialControlU = [0.90 * state.u2pi, 0];
state.intrinsicPhaseRad = [0, state.phasePerU * uStar];
measureFn = @(controlU) 20 + cos(state.phasePerU * (controlU(1) - uStar));

result = runFsrev(state, cfg.fsrev, measureFn);
wrappedError = mod(result.controlU(1) - uStar + state.u2pi / 2, state.u2pi) - state.u2pi / 2;
assert(abs(wrappedError) < 1e-10, ...
    'FS-REV atan2 sign/reference must match the brute-force maximum for a wrapped single-channel sinusoid.');

disp('test_fsrev_wang2024_convention:PASS');

function intensity = iLoggedWang2024Measure(controlU)
global FSREV_WANG2024_SAMPLE_LOG;
FSREV_WANG2024_SAMPLE_LOG(end + 1) = controlU(1);
intensity = 10 + cos(2 * pi * controlU(1) / (7.5^2) - 0.4);
end
