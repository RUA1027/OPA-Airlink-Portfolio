# OPA-Airlink | Closed-loop calibration for free-space optical links

> **Development disclosure.** I prepared this GitHub showcase after the competition and did not publish the code and results as the experiments progressed. I used AI-assisted programming. I manually verified the implementation, checked the underlying optical model and measurement counts, reviewed the bench results and corrected the evaluation workflow.

Silicon optical phased arrays steer light by controlling the phases of many emitters. Fabrication offsets and thermal response make the actual phase differ from its nominal value. A closed-loop channel search can restore the target beam, but it is costly when every angle and wavelength needs calibration. OPA-Airlink was a team competition project exploring multi-beam free-space communications. I proposed the calibration approach, led the algorithm, simulation and control-software work, and helped assemble the optical testbed.

The method treats the intensity response of a channel as a phase-shifting interferogram. Five equally spaced samples estimate the phase in closed form. The MATLAB simulator compares methods through a common measurement interface and channel schedule. The hardware controller records measurement counts and applies acceptance checks to proposed updates.

## Results

In the [seeded 64-channel MATLAB comparison](results/simulation/algorithm-summary.csv), five-point stepping reached 98.1% of the ideal target intensity in 1,280 objective evaluations. mREV reached 91.2% in 33,664 evaluations.

- **Matched target and wavelength, one 64-channel hardware comparison.** Five-point phase stepping used **1,793 measurements and 303 s**. Modified rotating-element search (mREV) used **76,159 measurements and 6,070 s** over the same number of rounds. The five-point run reached **98.5%** of the mREV run's final integrated signal. The **42.5×** and **20.1×** factors describe full-run measurement and time ratios for this pair.
- **At comparable signal.** Round-end records bound the measurement ratio to about **5–15×** at the five-point run's final signal. Both runs started from different initial controls. Repeated runs with matched starts would be needed to estimate a general speedup.
- **Multi-target bench evaluation.** Across **55 bench runs at 52 targets** over approximately **1531–1566 nm**, the saved results gave mean spot widths of roughly **0.18° × 0.20°**.

![Recorded intensity and measurement counts in the same-target hardware comparison](report/figures/single_point.png)

The [single-target measurement summary](results/single-target/summary.csv) and [round-level values](results/single-target/rounds.csv) were extracted from the saved hardware records.

## Run and inspect

In MATLAB:

```matlab
addpath('algo/simulation')
test_fsrev_wang2024_convention
test_fsrev_integration
result = main_compare_calibration();
```

`algo/hardware_code/` contains the controller and device adapters. Running it on a new bench requires the instrument addresses, driver libraries and a configuration verified for that optical setup. Start with `exp_default_config` and set the bench-specific fields before calling `exp_run_calibration`. The [technical report](report/OPA_Report.tex) documents the simulation assumptions, hardware comparison and evaluation boundaries.
