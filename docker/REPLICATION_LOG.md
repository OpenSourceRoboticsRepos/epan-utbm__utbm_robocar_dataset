---
venue: IROS
year: 2020
repo: epan-utbm__utbm_robocar_dataset
url: https://github.com/epan-utbm/utbm_robocar_dataset
commit: 3e229a8
paper: EU Long-term Dataset with Multiple Sensors for Autonomous Driving
languages: C++, ROS launch/XML
ros: ROS 1 Melodic (dataset recorded with Kinetic)
upstream_docker: none
replication_files: CLAUDE.md, Dockerfile, docker/fetch_data.sh, docker/demo/{run_demo.sh, utbm_play_headless.launch, loam_velodyne_headless.launch, lego_loam_headless.launch, rate_check.py, traj_recorder.py, eval_traj.py, baginfo_tail.py}
base_image: osrf/ros:melodic-desktop-full
gpu_required: "no"
data: downloaded first 640 MiB of the public 2018-07-19 non-image rosbag (3.1 GB total; ~194 s of driving) + its 1.2 MB index tail, via HTTP Range, no account
demo: whole-sequence topic rates from the bag index + live headless playback with the dataset launch file (rates vs paper Fig. 4), then loam_velodyne (and LeGO-LOAM) on the first 180 s, evaluated against GPS-RTK and against the repo's published result files
run_command: docker/fetch_data.sh <data> && docker build -t osrr/epan-utbm__utbm_robocar_dataset:demo . && docker run --rm --name osrr_utbm -e ROS_DOMAIN_ID=252 -e RUN_LEGO=1 -v <data>:/data osrr/epan-utbm__utbm_robocar_dataset:demo
result: success
result_detail: "all 9 sensor streams match the paper's rates (Velodyne 2x10, ibeo 12.5, SICK 50, IMU 100, NMEA 15 Hz; derived clouds ~47.5k pts @10 Hz, RTK fix 5 Hz); first 180 s (1130 m): loam_velodyne ATE 4.56 m (repo's result 8.77 m), LeGO-LOAM ATE 3.40 m (repo 3.45 m); PASS"
fixes: ROS apt key refreshed (expired 2025) and packages.ros.org melodic repo instead of the snapshot list; GTSAM from ppa:borglab/gtsam-release-4.0; generate cloud_msgs before building LeGO-LOAM (missing dependency); drop -march=native from loam_velodyne (multiScanRegistration segfault, exit -11, with distro PCL); copy sub-packages into the workspace (repo root is itself a catkin package); headless launch files (no rviz, no ibeo/camera tools); truncated bag reindexed
image_size: 2.82 GB
build_minutes: 6
work_minutes: 45
date: "2026-12-06"
---

## Summary

Dataset paper. The repo (branch `baselines`) has the dataset playback launch file, camera calibrations, the GNSS
driver, and the forks used for the paper's lidar-odometry baselines (loam_velodyne, LeGO-LOAM, a hector pose
estimation variant) plus their published trajectories and the GPS-RTK ground truth for the 2018-07-19 sequence.
The dataset bags are public on drive.utbm.fr (Nextcloud share links, no account). I fetched the first 640 MiB of
the recommended 2018-07-19 non-image bag (3.1 GB) with HTTP Range, plus its index section, and built a ROS Melodic
image with the drivers and both LOAM baselines. The demo checks the topic rates against the paper (Fig. 4) both
for the whole 926 s sequence (from the bag index) and live through the dataset launch file, then runs
loam_velodyne and LeGO-LOAM on the first 180 s (1.13 km). It compares them with GPS-RTK (recorded live from the
bag's NMEA stream) and with the repo's published result files on the same part of the sequence. Rates all
match. LeGO-LOAM matches the repo's result (ATE 3.40 m vs 3.45 m). loam_velodyne's ATE is 4.56 m vs 8.77 m from
the repo file, so same order and better. The paper reports no numeric odometry results, so the repo's result
files are the reference. CPU only.

## Repository

- `launch/utbm_dataset_play.launch`: rosbag play + Velodyne packet->cloud (left/right with view sectors), ibeo
  sick_ldmrs_tools, XB3/BB2 stereo, GNSS (nmea_topic_driver, utm_odometry_node, Magellan driver), static tf, rviz.
- `drivers/magellan_proflex500/` (driver + `utbm_nmea_msgs`), `camera_info/`, `imu/imu-test.bag`.
- `baselines/loam_velodyne` (laboshinl fork; HDL-32 multi-scan), `baselines/LeGO-LOAM` (32-ring params, GTSAM),
  `baselines/utbm_pose_estimation` (needs hector_pose_estimation_core; not built), `baselines/results/`
  (2018-07-19 trajectories as x y z lines without timestamps, `ground_truth/GPS-RTK-20180719.txt` at 5 Hz).
- Dataset page: https://epan-utbm.github.io/utbm_robocar_dataset/. 11 long-term runs (2018-05 to 2019-04) +
  roundabout runs, each as an image and a non-image bag. 2018-07-19 is marked as the best one for evaluation.

## Steps

1. Read README, launch files, the paper (arXiv 1909.03330). The paper's Table II/Fig. 4 give the sensors and
   publish rates (Velodyne 2x10 Hz, ibeo 12.5, GNSS 15, IMU 100, SICK 50, radar 25, cameras 8/8/16/15 Hz). It
   lists loam_velodyne and LeGO-LOAM as baselines but gives no numbers.
2. Data: the share links resolve to `https://drive.utbm.fr/public.php/dav/files/<token>` and support Range. The
   2018-07-19 non-image bag is 3.1 GB, and a single connection ran at ~0.2 MB/s. I read the header (index_pos)
   and downloaded only the index section (1.2 MB). `docker/demo/baginfo_tail.py` parses its connection and
   chunk-info records to get per-topic counts for the whole sequence. `rosbag info` on a sparse file failed
   because it also reads every chunk header. The bag head was fetched in parallel 32 MiB pieces (12 connections,
   ~2.3 MB/s, 640 MiB in 6.7 min). The truncated bag is reindexed in the container (1292 chunks, 194 s).
3. Docker: `osrf/ros:melodic-desktop-full`. Its snapshot apt list was replaced by packages.ros.org with the
   current key. Installed velodyne-pointcloud, nmea-navsat-driver, gps-common, nmea-msgs and GTSAM 4.0 (borglab
   PPA). The repo root has a package.xml, so catkin would not descend into it: the sub-packages are copied into
   the workspace.
   - Build 1: `cloud_msgs/cloud_info.h: No such file or directory` (LeGO-LOAM transformFusion has no dependency
     on the generated messages; upstream says `catkin_make -j1`). Fix: `catkin_make cloud_msgs_generate_messages`
     first. Build then took ~1 min for the code, ~6 min in total.
4. First test run: no LOAM output. `multiScanRegistration` died with exit code -11 on the first cloud. Cause:
   `add_definitions(-march=native)` in loam_velodyne's CMakeLists vs. the distro PCL (an Eigen alignment
   mismatch). The flag is commented out in the image copy only. Also fixed two bugs in my own scripts: a
   py2 bytes index in baginfo_tail.py, and rate_check counted messages received before /clock started.
5. Test with 60 s at 0.5x: PASS (ATE 1.21 m over 145 m). Final run: 180 s segment, LOAM at 0.25x (upstream
   launch uses 0.1x), LeGO-LOAM at 1x as upstream. Host load 10-13 (other replications running). Total 988 s,
   of which LOAM took 732 s wall time.

## Result

Whole 2018-07-19 sequence (926.7 s) from the bag index:
```
/nmea_sentence            13901 msgs   15.00 Hz      (paper: 15 Hz)
/imu/data                 92673 msgs  100.01 Hz      (paper: 100 Hz)
/cloud  (ibeo LUX)        11582 msgs   12.50 Hz      (paper: 12.5 Hz)
/objects (ibeo LUX)       11579 msgs   12.50 Hz
/scan   (SICK LMS100)     46197 msgs   49.85 Hz      (paper: 50 Hz)
/hdl32e_left/velodyne_packets   9259 msgs  9.99 Hz   (paper: 10 Hz)
/hdl32e_right/velodyne_packets  9259 msgs  9.99 Hz   (paper: 10 Hz)
(+ /velocity, /imu/mag, /imu_data_str at 100 Hz; no radar or camera topics in the non-image bag)
```
Live playback through the dataset launch file (30 s at 1x):
```
/hdl32e_left/velodyne_points         9.99     10.0    300  left cloud (velodyne_pointcloud, launch file) OK
/hdl32e_right/velodyne_points        9.97     10.0    300  right cloud (velodyne_pointcloud, launch file) OK
/cloud                              12.49     12.5    375  ibeo LUX 4L point cloud OK
/scan                               49.95     50.0   1497  SICK LMS100 OK
/imu/data                          100.03    100.0   3001  Xsens MTi-28A OK
/nmea_sentence                      14.96     15.0    449  Magellan ProFlex 500 NMEA OK
/fix                                 4.99        -    150  NavSatFix (nmea_topic_driver, launch file)
/odom                                4.99        -    150  UTM odometry (gps_common, launch file)
/hdl32e_left/velodyne_points: 47635 points/scan on average
RATE_CHECK: OK
```
Baselines on the first 180 s (host load ~10-13):
```
[demo] === 3) loam_velodyne baseline: first 180 s of 2018-07-19 at rate 0.25 (upstream launch uses 0.1) ===
GPS: 900 fixes over 179.8 s, status values [2]            (2 = GBAS fix, i.e. RTK)
EST: 889 poses over 177.8 s (5.00 Hz)
THIS RUN: pairs=889 path=1130.4 m ATE_RMSE=4.56 m ATE_max=8.94 m ATE_RMSE/path=0.40%
REPO RESULT loam_velodyne_20180719.txt (first 19.4% of the sequence): pairs=897 path=1133.0 m ATE_RMSE=8.77 m ATE_max=17.97 m ATE_RMSE/path=0.77%
REPO RESULT loam_velodyne_20180719.txt (first 100.0% of the sequence): pairs=4619 path=4999.7 m ATE_RMSE=14.52 m ATE_max=37.63 m ATE_RMSE/path=0.29%
REPO RESULT lego_loam_20180719.txt (first 19.4% of the sequence): pairs=450 path=1129.1 m ATE_RMSE=3.45 m ATE_max=7.01 m ATE_RMSE/path=0.31%
REPO RESULT lego_loam_20180719.txt (first 100.0% of the sequence): pairs=2315 path=4990.5 m ATE_RMSE=15.24 m ATE_max=35.40 m ATE_RMSE/path=0.31%
[demo] === 4) LeGO-LOAM baseline: first 180 s at 1x (real time, as upstream) ===
EST: 450 poses over 179.7 s (2.50 Hz)
THIS RUN: pairs=450 path=1127.8 m ATE_RMSE=3.40 m ATE_max=6.65 m ATE_RMSE/path=0.30%
[demo] rates vs paper: OK; loam_velodyne: ATE_RMSE=4.561 m over 1130.4 m (coverage 0.988)
[demo] RESULT: PASS
```
How the trajectories are evaluated:
- This run: poses are paired with GPS fixes by timestamp (within 0.15 s), then rigidly aligned (Umeyama, no
  scale) before computing the ATE.
- Repo files: they have no timestamps, so samples are paired by uniform-time index scaling. The output rates
  agree with this: LOAM gives 5 Hz and LeGO-LOAM gives 2.5 Hz, both in our run and in the repo files (4619 and
  2315 lines over 926.7 s).

PASS criteria: every rate within 10% of the paper, and LOAM covers at least 80% of the segment with ATE/path
below 2%.

## How to reproduce

```
git clone -b osrr-replication https://github.com/OpenSourceRoboticsRepos/epan-utbm__utbm_robocar_dataset.git
cd epan-utbm__utbm_robocar_dataset
docker/fetch_data.sh /data/ecervera/replication_scratch/epan-utbm__utbm_robocar_dataset/data     # 640 MiB, ~7 min
docker build --progress=plain -t osrr/epan-utbm__utbm_robocar_dataset:demo .
docker run --rm --name osrr_utbm -e ROS_DOMAIN_ID=252 -e RUN_LEGO=1 \
  -v /data/ecervera/replication_scratch/epan-utbm__utbm_robocar_dataset/data:/data osrr/epan-utbm__utbm_robocar_dataset:demo
# knobs: SEG_SECONDS (180), LOAM_RATE (0.25), RATE_SECONDS (30), RUN_LEGO (0); outputs in <data>/out
```
Build log: /data/ecervera/replication_scratch/epan-utbm__utbm_robocar_dataset/build3.log. Run log: final_run.log in the same folder.

## Limitations / notes

- The paper gives no numeric baseline results. The reference numbers are my evaluation of the repo's published
  trajectory files against its GPS-RTK file, on the same first 19.4% of the sequence. Those files have no
  timestamps, so that pairing is approximate.
- Only the first ~194 s of one sequence were downloaded, not the whole 3.1 GB bag, and the baselines ran on
  180 s of it (1.13 km of the ~5 km loop). Full-sequence rates come from the bag index only.
- Not covered:
  - Radar and the cameras: the image bags were not downloaded. Radar is not in the bags (repo issue #13).
  - ibeo sick_ldmrs_tools post-processing and the XB3 driver: not released for Melodic. The bag already holds
    the ibeo /cloud and /objects.
  - utbm_pose_estimation (hector) and rviz.
- LOAM ran at 0.25x instead of the upstream 0.1x to save time, without `-march=native`. Results are not
  deterministic: 4.56 m here vs 8.77 m in the repo file. The machine was shared (load 10-13, CPU only), which
  matters for LeGO-LOAM since it runs in real time.
- Ground truth in the demo is the bag's own NMEA stream (RTK fix status 2 on the whole segment) converted to UTM
  by gps_common. That is how the repo's launch files produce it.
