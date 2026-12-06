#!/usr/bin/env python
"""Evaluate a lidar-odometry trajectory against GPS-RTK.
  eval_traj.py run <est.csv> <gps.csv> <seg_seconds>   -> time-associated, rigid (Umeyama, no scale) alignment
  eval_traj.py ref <est.txt> <gt.txt> <fraction>        -> repo's published results (x y z per line, no stamps):
        both files are assumed uniformly sampled over the same 926.7 s, so est sample i is paired with gt sample
        round(i*len(gt)/len(est)); only the first <fraction> of the sequence is evaluated (1 = whole sequence).
Prints the number of pairs, GT path length, ATE RMSE / max after rigid alignment and ATE RMSE / path length."""
from __future__ import print_function
import sys
import numpy as np

def umeyama(src, dst):
    ms, md = src.mean(0), dst.mean(0)
    S = (dst - md).T.dot(src - ms) / len(src)
    U, D, Vt = np.linalg.svd(S)
    W = np.eye(3)
    if np.linalg.det(U) * np.linalg.det(Vt) < 0:
        W[2, 2] = -1
    R = U.dot(W).dot(Vt)
    return R, md - R.dot(ms)

def metrics(est, gt, label):
    R, t = umeyama(est, gt)
    a = est.dot(R.T) + t
    err = np.linalg.norm(a - gt, axis=1)
    length = np.sum(np.linalg.norm(np.diff(gt, axis=0), axis=1))
    rmse = np.sqrt(np.mean(err ** 2))
    print('%s: pairs=%d path=%.1f m ATE_RMSE=%.2f m ATE_max=%.2f m ATE_RMSE/path=%.2f%%'
          % (label, len(est), length, rmse, err.max(), 100 * rmse / max(length, 1e-9)))
    return np.sqrt(np.mean(err ** 2)), length

if sys.argv[1] == 'run':
    est = np.loadtxt(sys.argv[2], ndmin=2); gps = np.loadtxt(sys.argv[3], ndmin=2); seg = float(sys.argv[4])
    if len(est) < 10 or len(gps) < 10:
        print('EVAL: too few poses (est=%d gps=%d)' % (len(est), len(gps))); sys.exit(1)
    t0 = gps[0, 0]
    print('GPS: %d fixes over %.1f s, status values %s' % (len(gps), gps[-1, 0] - t0,
          sorted(set(gps[:, 4].astype(int).tolist())) if gps.shape[1] > 4 else '-'))
    print('EST: %d poses over %.1f s (%.2f Hz)' % (len(est), est[-1, 0] - est[0, 0],
          (len(est) - 1) / max(est[-1, 0] - est[0, 0], 1e-9)))
    idx = np.searchsorted(gps[:, 0], est[:, 0])
    pairs = []
    for i, j in enumerate(idx):
        best = None
        for jj in (j - 1, j):
            if 0 <= jj < len(gps) and (best is None or abs(gps[jj, 0] - est[i, 0]) < abs(gps[best, 0] - est[i, 0])):
                best = jj
        if best is not None and abs(gps[best, 0] - est[i, 0]) < 0.15:
            pairs.append((i, best))
    pairs = np.array(pairs)
    cover = (est[pairs[-1, 0], 0] - est[pairs[0, 0], 0]) / seg if len(pairs) else 0
    print('coverage of the segment: %.0f%%' % (100 * cover))
    ate, length = metrics(est[pairs[:, 0], 1:4], gps[pairs[:, 1], 1:4], 'THIS RUN')
    print('EVAL_RESULT ate=%.3f length=%.1f coverage=%.3f' % (ate, length, cover))
else:
    est = np.loadtxt(sys.argv[2]); gt = np.loadtxt(sys.argv[3]); frac = float(sys.argv[4])
    n = int(round(frac * len(est)))
    j = np.minimum(np.round(np.arange(n) * float(len(gt)) / len(est)).astype(int), len(gt) - 1)
    metrics(est[:n], gt[j], 'REPO RESULT %s (first %.1f%% of the sequence)' % (sys.argv[2].split('/')[-1], 100 * frac))
