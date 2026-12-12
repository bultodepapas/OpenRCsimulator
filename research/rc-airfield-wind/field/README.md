# Public field comparisons for M5-W-AUD-22 and M5-W-AUD-27

These are exploratory, reproducible analyses of measured wind. They do not admit a weather law, demonstrate a flying outcome, or qualify an obstacle model. The observations cover one mountainous sonic site and one direction at one hill, not a representative collection of RC airfields. The selection was not preregistered; use it to design a later blinded field decision.

## One-point turbulence: SPLASH ASFS-30

[Cox et al., ASFS-30 level 2 v2](https://doi.org/10.5281/zenodo.10313895) collected 3-axis wind with a Metek uSonic-Cage MP at Kettle Ponds Annex, Colorado. The source files identify nominal sensor height **4.62 m**, with actual clearance depending on snow depth. The [measurement paper](https://doi.org/10.5194/essd-17-1481-2025) describes a sloping alpine meadow, local 4–7° slopes, and summer cattle fencing. The site is not an open, level RC strip. The product converts native 20 Hz data to 10 Hz and rotates the winds to earth coordinates. The files describe their quality control as minor; they do not contain per-sample sonic diagnostic flags. The source is [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Cite Cox et al. and the dataset DOI when reusing it.

We use `metek_u`, `metek_v`, `metek_w`, in m/s, and the published time grid in milliseconds. The hour begins 18:00 UTC on **2022-06-15** for fitting. The held-out **2022-06-25** day was chosen before examining spectra. Its original 18:00 hour had a much weaker horizontal mean than the training hour. For a closer-speed comparison, after observing that mismatch we also selected the hour with the closest horizontal mean among 12:00–23:00 UTC on that day, using only the mean; that selected 22:00. Both held-out results remain below. This post-hoc choice and one holdout day preclude a blinded generalization claim.

The code rejects a non-100-ms time grid and splits each hour into 30 nonoverlapping 120 s windows. It discards a whole window if any component is missing, nonfinite, or has magnitude at least 50 m/s. All three reported hours retained 28 windows (56 minutes); windows 0 and 15 were excluded. For each hour, it rotates east/north components along and across the horizontal hourly vector mean, linearly detrends each window, applies a periodic Hann window and averages one-sided periodograms. The reported band integrals cover `[0.02,0.1)`, `[0.1,0.5)`, and `[0.5,2.0)` Hz in `(m/s)²`. No interpolation fills missing wind. The fitted and holdout horizontal mean speeds were 4.07 and 3.92 m/s; the original fixed-time holdout was 0.34 m/s and its mean direction is poorly defined. Neither stability nor snow clearance was independently selected here.

The finite-mode comparison is a Python expression of the existing source algorithm, not a flight run. It fixes 64 modes, wavelengths 2–100 m, coherence input 4 s, roughness 0.03 m, nominal sensor height 4.62 m and no gust events. Each hour's measured mean sets the direction and the reference 10 m mean through the neutral profile. Training seeds are 100–115; held-out seeds are 200–215. The equal-mode control fits one nonnegative global variance scale to the nine measured training bands. The experimental candidate fits four nonnegative variance scales, one for each consecutive 16-mode wavelength stratum. Optimization gives each training band equal relative weight. Fitted candidate scales, relative to nominal `rms_mps=1`, are `[0.5795, 1.4040, 19.4759, 0.0]`; the equal scale is 0.7465. Calibration sums the four group spectra and assumes cross-group terms average away. On holdout the code **actually sums the time signals**, scaling each group amplitude by the square root of its fitted variance scale, and averages the resulting spectra across the 16 held-out seeds.

The independent reference is a stationary scalar Ornstein–Uhlenbeck process for each of the three measured components. Its six parameters (variance and correlation time per component) are fitted to the same training bands; they are then frozen. Its expected band energies include the same 120 s linear-detrend and Hann estimator, rather than comparing unwindowed analytic spectra to windowed measurements. It does not model a spatial wind field or a moving aircraft.

| Relative RMSE across the nine component/band energies | Equal finite modes | Weighted modes | Independent OU |
| --- | ---: | ---: | ---: |
| Training fit, group-spectrum approximation | 0.655 | 0.602 | 0.241 |
| Held-out day, speed-matched 22:00, **summed signals** | 0.793 | 0.722 | 0.694 |
| Held-out day, fixed 18:00, **summed signals** | 3.225 | 4.597 | 5.418 |

On the speed-matched holdout, measured along-wind variance at 0.02–0.1 Hz was **0.1622 (m/s)²**; the realized equal and weighted fields gave 0.00355 and 0.00938. The independent OU gave 0.3594. Thus the weighted candidate slightly improved this aggregate score while all three substantially missed at least that band; the candidate also degraded at the much calmer fixed-time hour. The fixed mode count, wavelength bounds and coherence input were not optimized. Results do not establish that all settings of the existing field fail, that the weighted version is useful, or that the OU reference resolves station-to-station coherence. There are no uncertainty intervals, multi-site trials, aircraft loads, physical pilot judgments or performance measurements.

The Python coefficient recipe was spot-checked against the actual production `WindSpatialField` using seed 107, world epoch 0, reference wind 3 m/s from 225° at 10 m, nominal RMS 1 m/s, 64 modes, wavelengths 2–100 m and coherence input 4 s. At N=E=0 and 4.62 m height, six times from 0 to 3,599.9 s agreed over 18 NED components to a maximum absolute difference of `1.78e-13 m/s`. The [production probe](../probe_sonic_modes.gd) and [Python probe](mode_probe.py) are separate; this narrow check does not replace native/reference parity or validate the whole field.

### Source identity

The pinned original v2 archive is `ASFS-30_Level2_SPLASH2021-2023.zip`, Zenodo record 10313895, 18,579,942,554 bytes, publisher MD5 `bda95a582159784fcfb0232a3843c0bc`. Its two selected daily members are obtained by range access and ZIP CRC checks and then verified against these SHA-256 values:

| File `sledwind10hz.asfs30.level2.0.<date>.000000.nc` | SHA-256 |
| --- | --- |
| 20220615 | `1f931ae8232996e4f9658869df16b602efe10051739778ae28e48eb381218bb5` |
| 20220625 | `6b44c676c5ef47f2489df592d7cfe7a16a0c69642f0de39d480bb0ef0afca22d` |

The [newer v2.1 release](https://doi.org/10.5281/zenodo.14641866) explicitly retains the v2 `sledwind10hz` files; its update concerns `sledseb` flux products. The range reader requires HTTP 206 and the expected `Content-Range`, checks member CRC and verifies the recorded SHA-256. It does not hash the full 18.6 GB archive. If the server no longer supports ranges, download the published archive separately and extract the two named members; the hashes still apply. No bulk source data is committed here.

## Measured obstacle transect: Askervein

[Sanz Rodrigo's Wakebench Askervein v1 dataset](https://doi.org/10.5281/zenodo.4095052) digitizes the 1983 field reports; it is [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). We use the source's fractional speedup values at 10 m above the local surface, for the approximately 210° inflow case. The [benchmark description](https://wemep.readthedocs.io/en/latest/windconditions/benchmarks/askervein.html) documents the hill and runs. The original column named `FSR` is the comparison quantity; the code does not reconstruct it from the separately reported speed column. It rejects the missing sentinel `-999` and uses the first AA occurrence of the center-point sonic, not the repeated B-line occurrence. Input `askervein_validation1.txt` SHA-256 is `3143c40eae2eff7b162bceb5f46680a129fb3cc7bbaabad3160d80c605411086`.

The current flat mean at a fixed AGL height gives zero fractional speedup. For an exploratory comparator, least squares fits an intercept, surveyed station elevation / 125 m, and the local elevation grade along the approximately 043° grid transect, using only the **nine A-line** observations. For each point, grade is a chord through its neighboring surveyed stations (one-sided at an endpoint). It then predicts the **13 distinct AA-line** observations without using their wind values. AA terrain heights are inputs, not withheld geometry. The AA line includes mixed sensors and omits AANE50, whose FSR is missing. The resulting FSR RMSE is **0.3468** for flat mean and **0.2036** for the surrogate; its worst absolute error is **0.4238**, at AANE10 (observed 0.680, predicted 0.256). The fitted A-line RMSE is 0.2470. [Full point results](askervein_results.json) and [the fit](askervein.py) are retained for review.

This regression is a statistical diagnostic, not a mass-consistent wind law. It does not enforce a flat limit or wall tangency and uses one measured hill, one event, and one direction. A and AA are withheld transects of the **same** event, not independent days or reversed wind. The available measurements and terrain map cannot by themselves establish vertical velocity, turbulence, lee separation, or a released ridge. Full surveyed geometry, directional holdouts, spatial refinement and flight checks remain necessary.

## Two-point spatial diagnostic

Chougule et al. report measured vertical-velocity magnitude-squared coherence for two sonics 0.63 m apart across the wind, at approximately 5.15 m above ground. At streamwise wavenumber times separation near one, the ragged observation curves in Fig. 11 read approximately 0.15–0.25 at `z/L = +0.08` and 0.25–0.35 at `z/L = −0.08`. These ranges represent visual reading precision, not statistical confidence intervals. [Measured stable and unstable cases, Fig. 11](https://backend.orbit.dtu.dk/ws/files/132539279/Chougule_us_2017_JAS_buoyRDT_5param_.pdf#page=17) · [HATS array geometry, Table 1](https://researchmgt.monash.edu/ws/portalfiles/portal/41411526/41411442_oa.pdf#page=3)

Run `hats_coherence.py` in the Python environment below. The two virtual masts share each of 16 wind realizations. The experiment uses a northward mean of 3.8 m/s at mast height, 600 s at 20 Hz per seed, and five disjoint 120 s Hann windows with linear detrending. Average the two autospectra and the complex cross-spectrum across all windows and seeds, then compute `abs(Sab)^2/(Saa*Sbb)`. At 0.9583 Hz, Taylor's conversion gives `k1 * dy = 0.9983`. Equal and SPLASH-weighted modes yielded 0.7139 and 0.7141. Neither mode prescription models stability. The test uses an illustrative speed, and reads only one scale and component from the paper. The NCAR five-minute archive cannot reconstruct the 20 Hz observations. [Two-point experiment](hats_coherence.py) · [NCAR averaged product](https://doi.org/10.5065/D6X34VWV)

## Reproduce

Use Linux/Python 3.12; this run used NumPy 1.26.4, SciPy 1.11.4, netCDF4 1.7.4 and cftime 1.6.5. Install them in a disposable environment. The example keeps all dependencies and bulk input in a unique temporary directory:

```sh
field_tmp=$(mktemp -d -t openrc-field-XXXXXXXX)
python3 -m pip install --target "$field_tmp/python" \
  'numpy==1.26.4' 'scipy==1.11.4' 'netCDF4==1.7.4' 'cftime==1.6.5'
python3 research/rc-airfield-wind/field/acquire_splash.py "$field_tmp"
curl -fL 'https://zenodo.org/records/4095052/files/askervein_validation1.txt?download=1' \
  -o "$field_tmp/askervein_validation1.txt"
PYTHONPATH="$field_tmp/python" OPENBLAS_NUM_THREADS=1 python3 \
  research/rc-airfield-wind/field/splash_spectra.py \
  "$field_tmp/sledwind10hz.asfs30.level2.0.20220615.000000.nc" \
  "$field_tmp/sledwind10hz.asfs30.level2.0.20220625.000000.nc" > "$field_tmp/splash_results.json"
PYTHONPATH="$field_tmp/python" python3 research/rc-airfield-wind/field/askervein.py \
  "$field_tmp/askervein_validation1.txt" > "$field_tmp/askervein_results.json"
PYTHONPATH="$field_tmp/python" OPENBLAS_NUM_THREADS=1 \
  OPENRC_ASKERVEIN_VALIDATION="$field_tmp/askervein_validation1.txt" \
  python3 research/rc-airfield-wind/field/test_field.py
```

The [complete sonic results](splash_results.json) include all measured and predicted bands, retained window numbers, seeds and fitted weights. The tests compare the mode expression to the production spot-check, verify the OU estimator independently with random OU realizations, check sinusoid energy and missing-window handling, exercise the measured transect, and reject an invalid input hash or unbounded HTTP response. Delete the temporary directory when finished.
