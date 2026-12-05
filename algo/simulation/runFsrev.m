function result = runFsrev(state, cfgFsrev, measureFn)
%RUNFSREV Four-step rotating element electric field vector calibration.
%
%   result = runFsrev(state, cfgFsrev, measureFn)
%
%   FS-REV uses the four-step rotating-element convention described by
%   Wang 2024: starting from the current channel setting, sample four
%   quarter-period phase shifts. The implementation keeps the same round
%   rollback, channel schedule, and metric style as run5pps so the two
%   algorithms can be compared directly.

arguments
    state (1,1) struct
    cfgFsrev (1,1) struct
    measureFn (1,1) function_handle
end

numChannels = state.numChannels;
maxRounds = cfgFsrev.maxRounds;
omega = state.phasePerU;
u2pi = state.u2pi;
uMin = cfgFsrev.controlMin;
uMax = cfgFsrev.controlMax;
truthState = iResolveTruthState(state, cfgFsrev);

if isfield(cfgFsrev, 'channelSchedule')
    schedule = cfgFsrev.channelSchedule;
else
    schedule = repmat(1:numChannels, maxRounds, 1);
end

if size(schedule, 1) < maxRounds || size(schedule, 2) ~= numChannels
    error('opa_sim:runFsrev:InvalidSchedule', 'Invalid channelSchedule size.');
end

controlU = state.initialControlU;
evalCount = 0;

roundTargetIntensityTrue = zeros(1, maxRounds);
roundEvalCount = zeros(1, maxRounds);
roundAccepted = false(1, maxRounds);

channelIntensityHistory = zeros(1, maxRounds * numChannels + 1);
channelIntensityHistory(1) = computeTargetIntensity(controlU, truthState);
channelEvalHistory = zeros(1, maxRounds * numChannels + 1);
channelEvalHistory(1) = 0;
stepCount = 1;

prevRoundIntensity = computeTargetIntensity(controlU, truthState);

for roundIdx = 1:maxRounds
    channelOrder = schedule(roundIdx, :);
    evalCountStart = evalCount;
    controlUBeforeRound = controlU;

    for orderIdx = 1:numChannels
        channelIdx = channelOrder(orderIdx);
        [uOpt, localEval] = iFourStepByChannel( ...
            controlU, channelIdx, omega, uMin, uMax, u2pi, measureFn);
        controlU(channelIdx) = uOpt;
        evalCount = evalCount + localEval;
        stepCount = stepCount + 1;
        channelIntensityHistory(stepCount) = computeTargetIntensity(controlU, truthState);
        channelEvalHistory(stepCount) = evalCount;
    end

    roundCandidateIntensity = computeTargetIntensity(controlU, truthState);
    if roundCandidateIntensity < prevRoundIntensity
        controlU = controlUBeforeRound;
        roundTargetIntensityTrue(roundIdx) = prevRoundIntensity;
        roundAccepted(roundIdx) = false;
    else
        prevRoundIntensity = roundCandidateIntensity;
        roundTargetIntensityTrue(roundIdx) = roundCandidateIntensity;
        roundAccepted(roundIdx) = true;
    end

    roundEvalCount(roundIdx) = evalCount - evalCountStart;
end

result = struct();
result.method = "FS-REV";
result.controlU = controlU;
result.evalCount = evalCount;
result.roundCount = maxRounds;
result.roundTargetIntensityTrue = roundTargetIntensityTrue;
result.roundEvalCount = roundEvalCount;
result.roundAccepted = roundAccepted;
result.channelIntensityHistory = channelIntensityHistory(1:stepCount);
result.channelEvalHistory = channelEvalHistory(1:stepCount);

result = attachSimulationMetrics(result, truthState);

end

function truthState = iResolveTruthState(state, cfgFsrev)
truthState = state;
if isfield(cfgFsrev, 'truthState')
    truthState = cfgFsrev.truthState;
end
end

function [uOpt, evalCount] = iFourStepByChannel(controlU, channelIdx, omega, uMin, uMax, u2pi, measureFn)
evalCount = 4;
deltaU = u2pi / 4;
u0 = controlU(channelIdx);
samplePoints = u0 + (0:3) * deltaU;
samplePoints = iWrapWindowIntoBounds(samplePoints, uMin, uMax, u2pi);

if ~all(isfinite(samplePoints)) || any(samplePoints < uMin) || any(samplePoints > uMax)
    uOpt = controlU(channelIdx);
    return;
end

I = zeros(1, 4);
for j = 1:4
    candidate = controlU;
    candidate(channelIdx) = samplePoints(j);
    I(j) = measureFn(candidate);
end

if ~all(isfinite(I)) || max(I) - min(I) <= eps(max(abs(I)) + 1)
    uOpt = controlU(channelIdx);
    return;
end

% FS-REV is the four-step phase-shifting form of REV. Wang 2024 writes the
% relation as an arctan ratio using I1..I4. For samples at phase offsets
% 0, pi/2, pi, 3pi/2 from the current setting, the quadrant-safe form of
% the same four-step estimate is atan2(I2-I4, I1-I3), which gives the
% phase increment from the first sample to the maximizing point.
deltaPhiOpt = atan2(I(2) - I(4), I(1) - I(3));
uRef = samplePoints(1);
uOpt = uRef + deltaPhiOpt / omega;

uOpt = mod(uOpt - uMin, u2pi) + uMin;
if uOpt > uMax
    uOpt = uMin;
end

end

function samplePoints = iWrapWindowIntoBounds(samplePoints, uMin, uMax, u2pi)
tol = 10 * eps(max([abs(uMin), abs(uMax), abs(u2pi), 1]));
if (uMax - uMin) + tol >= u2pi
    rawPoints = samplePoints;
    inBounds = rawPoints >= (uMin - tol) & rawPoints <= (uMax + tol);
    samplePoints = mod(rawPoints - uMin, u2pi) + uMin;
    samplePoints(inBounds) = min(max(rawPoints(inBounds), uMin), uMax);
    return;
end

if samplePoints(1) < uMin
    samplePoints = samplePoints + (uMin - samplePoints(1));
end
if samplePoints(end) > uMax
    samplePoints = samplePoints - (samplePoints(end) - uMax);
end
if samplePoints(1) < uMin || samplePoints(end) > uMax
    samplePoints(:) = NaN;
end
end
