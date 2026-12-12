"""Independent one-point OU spectral control, including the finite estimator."""
from __future__ import annotations

import math
import numpy as np
from scipy.optimize import minimize_scalar
from scipy.signal import get_window


def estimator_coefficients(rate: float, n: int, bands: tuple) -> np.ndarray:
    """Map stationary sample autocovariance to expected Hann periodogram bands.

    Linear detrending is a projection applied before windowing, as in scipy's
    periodogram. The returned row contracts with covariances for lags 0..n-1.
    """
    t = np.arange(n)
    distance = np.abs(t[:, None] - t[None, :])
    window = get_window("hann", n, fftbins=True)
    q = np.column_stack((np.ones(n), t - np.mean(t)))
    q /= np.linalg.norm(q, axis=0)
    frequencies = np.fft.rfftfreq(n, 1.0 / rate)
    result = []
    for low, high in bands:
        indices = np.flatnonzero((frequencies >= low) & (frequencies < high))
        if len(indices) == 0 or 0 in indices or (n % 2 == 0 and n // 2 in indices):
            raise ValueError("bands must contain non-DC, non-Nyquist bins")
        lag = np.arange(n)
        # One-sided PSD * df = 2 |FFT|² / (n * sum(window²)).
        kernel = np.cos(2 * np.pi * np.outer(indices, lag) / n).sum(axis=0)
        kernel *= 2.0 / (n * np.dot(window, window))
        matrix = kernel[distance] * np.outer(window, window)
        mq = matrix @ q
        matrix -= mq @ q.T + q @ mq.T - q @ (q.T @ mq) @ q.T
        coeff = np.array([np.trace(matrix)] + [2 * np.diagonal(matrix, offset=i).sum() for i in range(1, n)])
        result.append(coeff)
    return np.stack(result)


def predict(coeff: np.ndarray, rate: float, variance: float, time_scale: float) -> np.ndarray:
    corr = np.exp(-np.arange(coeff.shape[1]) / (rate * time_scale))
    return variance * (coeff @ corr)


def fit_components(target: np.ndarray, rate: float, n: int, bands: tuple) -> tuple[np.ndarray, np.ndarray]:
    coeff = estimator_coefficients(rate, n, bands)
    fitted = []
    for energies in target:
        if np.any(energies <= 0):
            raise ValueError("OU fitting requires positive band energies")
        def at(log_time: float) -> tuple[float, float]:
            scale = predict(coeff, rate, 1.0, math.exp(log_time)) / energies
            variance = max(0.0, float(scale.sum() / (scale @ scale)))
            return float(np.sum((variance * scale - 1.0)**2)), variance
        best = minimize_scalar(lambda x: at(x)[0], bounds=(math.log(0.02), math.log(1000)), method="bounded")
        if not best.success:
            raise ValueError("OU fit did not converge")
        fitted.append((at(best.x)[1], math.exp(best.x)))
    parameters = np.array(fitted)
    spectrum = np.stack([predict(coeff, rate, var, tau) for var, tau in parameters])
    return parameters, spectrum
