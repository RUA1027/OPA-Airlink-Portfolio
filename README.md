# OPA-Airlink | Closed-loop calibration for free-space optical links

> **Development disclosure.** I prepared this GitHub showcase after the competition and did not publish the code and results as the experiments progressed. I used AI-assisted programming. I manually verified the implementation, checked the underlying optical model and measurement counts, reviewed the bench results and corrected the evaluation workflow.

Each of the 64 emitters on our silicon optical phased array contributes a field at the receiver. Small phase offsets can turn a bright target spot into a speckled pattern. Calibration brings the emitters back into phase, but a voltage sweep on every channel took about 100 minutes for one recorded target. I adapted five-point phase-shifting interferometry to estimate each correction from a fixed number of readings.

OPA-Airlink was a three-student competition project on multi-beam free-space optical communication. I proposed the calibration method, built the MATLAB comparison framework and hardware controller, and helped assemble and align the optical path. The lab supplied the chip, packaging and bench platform. The measurements here concern beam calibration and pointing.

![Optical path from the tunable lasers, through the phased array, to the far-field detector](report/figures/setup_calibration_path.png)

The voltage source drives the on-chip heaters. A microscope objective and relay lenses image the far field onto a CCD. Horizontal position measures steering along the emitter array. The vertical position depends on the laser wavelength. [Photograph of the calibration bench](report/figures/opa_bench.png)

## Estimating a phase from five readings

Hold 63 emitters fixed and vary the remaining emitter. Its field interferes with the sum of the other fields, so the intensity at the target follows a sinusoid in the adjustable phase. Five samples spaced a quarter period apart give the phase offset through the Schwider–Hariharan formula. The heater phase is approximately proportional to dissipated power, so the controller spaces samples evenly in squared voltage. Equal voltage increments would produce uneven phase steps.

The controller shifts the sampling window when a heater approaches its control limits. A flat response leaves the channel unchanged. After estimating a correction, it takes two more readings to compare the candidate with a freshly measured baseline and the previous accepted signal. On this bench four rounds therefore cost one initial reading plus 64 channels × four rounds × seven readings, or 1,793 measurements. [Hardware update](algo/hardware_code/exp_run_5pps.m) · [Measurement interface](algo/hardware_code/exp_make_measure_fn.m)

## Simulation at a common target

In one seeded comparison the seven methods used the same 64-channel array and target, with 1% measurement noise. The coherent ideal is 4,096 intensity units. Four-step REV (FS-REV) is the closest comparison to five-point stepping (5PPS) because both estimate the phase directly. Modified rotating-element search (mREV) refines a grid at each round. [Full seven-method results](results/simulation/algorithm-summary.csv)

| Method | Objective evaluations | Final target intensity / ideal |
| --- | ---: | ---: |
| mREV | 33,664 | 91.2% |
| FS-REV | 1,024 | 97.3% |
| 5PPS | 1,280 | 98.1% |

![Simulated array far-field profiles before and after calibration, shown on linear and decibel scales](report/figures/sim_far_field.png)

The linear profiles show the target peak. The decibel scale reveals where energy goes outside the main lobe. A separate study used 20 paired simulations per condition to test errors in the assumed heater period. At a +10% phase-step error, 5PPS lost 2.94% of ideal target intensity and FS-REV lost 4.23%. At 2% measurement noise, only 20% of 5PPS runs and none of the FS-REV runs met the study's success threshold. The simulated rollback has access to a noiseless score. The hardware budget includes measurements for acceptance that the simulation omits. [Paired simulation entry point](algo/simulation/main_compare_phase_stepping_robustness.m) · [Threshold and experimental settings](report/OPA_Report.tex)

## One target measured on the chip

The two saved runs used CCD target (160, 175), wavelength 1561.781 nm and four rounds. They started from different control settings. The objective sums signal in columns around the target across all CCD rows. [Run totals](results/single-target/summary.csv) · [Round-by-round readings](results/single-target/rounds.csv)

| Quantity | 5PPS | mREV |
| --- | ---: | ---: |
| Measurements | 1,793 | 76,159 |
| Elapsed time | 302.7 s | 6,070.1 s |
| Initial integrated CCD signal | 386,072 | 377,274 |
| Final integrated CCD signal | 630,654 | 640,031 |

![Measured signal versus cumulative readings and the measurement cost of each hardware round](report/figures/single_point.png)

On this target, 5PPS reached 98.5% of the mREV final signal. The full runs differed by a factor of 42.5 in measurements and 20.1 in elapsed time. Much of that difference came from mREV's last round, which used 48,448 readings. At the *same signal level*, the round-end records put the mREV crossing between 9,088 and 27,711 readings, roughly 5 to 15 times the 5PPS budget. Generalizing that ratio would require repeated runs from matched starts.

## What the target patterns reveal

Across 55 calibrations at 52 distinct position/wavelength targets from 1530.8 to 1565.6 nm, the mean spot widths were 4.29 pixels along the array and 4.65 pixels along the wavelength axis. With the bench's fixed angular conversion, these correspond to approximately 0.184° and 0.200°. The stitched pattern images combine the best recorded frame for each target.

![Spot widths, two-axis pointing residuals and stitched smiley and ZJU patterns from the measured targets](report/figures/multipoint.png)

The brightest pixel generally landed within one column of the target, while its row lay 3.5 pixels below target on average. The CCD objective explains the difference in what the controller can correct. It responds to light moving between columns but sums over the rows. A vertical offset in the wavelength lookup can therefore persist through calibration.

## Run the simulation

Run the two checks and the comparison from the repository root in MATLAB.

```matlab
addpath('algo/simulation')
test_fsrev_wang2024_convention
test_fsrev_integration
result = main_compare_calibration();
```

The [simulation configuration](algo/simulation/defaultConfig.m) sets the array, noise and schedule. For a physical bench, set the instrument addresses, driver libraries and operating limits for that setup in the [hardware configuration](algo/hardware_code/exp_default_config.m) before using the [calibration entry point](algo/hardware_code/exp_run_calibration.m).
