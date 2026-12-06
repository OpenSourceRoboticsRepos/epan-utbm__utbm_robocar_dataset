# CLAUDE.md

## What this is

Companion repository of "EU Long-term Dataset with Multiple Sensors for Autonomous Driving" (Z. Yan, L. Sun,
T. Krajnik, Y. Ruichek, IROS 2020). The dataset itself (rosbags recorded with the UTBM robocar: 2x Velodyne HDL-32E,
ibeo LUX 4L, SICK LMS100, radar, 2 stereo + 2 fisheye cameras, Magellan ProFlex 500 GNSS with RTK, Xsens IMU;
ROS Kinetic) is hosted on drive.utbm.fr (public Nextcloud links on https://epan-utbm.github.io/utbm_robocar_dataset/).
This repo (default branch `baselines`) holds:

- `launch/utbm_dataset_play.launch` + `.rviz`: plays a bag with `--clock`, converts the Velodyne packets to clouds
  (left/right with view_direction/view_width to remove the mutual data shadow), ibeo post-processing
  (sick_ldmrs_tools), XB3/BB2 stereo, GNSS (nmea_topic_driver -> /fix, utm_odometry_node -> /odom, Magellan driver),
  static tf tree.
- `camera_info/`: camera calibration files. `imu/imu-test.bag`: small IMU test bag.
- `drivers/magellan_proflex500/`: `magellan_proflex500_driver` (C++, NMEA/odom helper + markers) and
  `utbm_nmea_msgs` (Gpgst.msg).
- `baselines/`: forks used for the lidar-odometry baselines of the paper:
  `loam_velodyne` (laboshinl fork, HDL-32 multi-scan registration; nodes multiScanRegistration, laserOdometry,
  laserMapping, transformMaintenance; output `/aft_mapped_to_init`), `LeGO-LOAM` (N_SCAN=32, ang_res_y=1.33,
  ang_bottom=30.67 for the HDL-32E; needs GTSAM 4.0; `cloud_msgs` messages), `utbm_pose_estimation`
  (hector_pose_estimation variant, needs hector_pose_estimation_core; not built here).
- `baselines/results/`: published trajectories for 2018-07-19 (`loam_velodyne`, `lego_loam`,
  `lego_loam_loop_closure`) and GPS-RTK ground truth (`ground_truth/GPS-RTK-20180719.txt`, x y z per line,
  ~5 Hz, no timestamps) + IMU dump.

The paper itself gives no numeric odometry results (only the sensor setup, rates in Fig. 4 and the baseline list);
the numbers to compare with are the repo's result files.

## Build (native, ROS Melodic/Kinetic)

The repo root is itself a catkin package (`utbm_robocar_dataset`), so catkin does not descend into the
sub-packages: copy `baselines/loam_velodyne`, `baselines/LeGO-LOAM/{LeGO-LOAM,cloud_msgs}` and
`drivers/magellan_proflex500` into a workspace. LeGO-LOAM needs the cloud_msgs headers generated first
(`catkin_make cloud_msgs_generate_messages` then `catkin_make`). apt deps: velodyne-pointcloud,
nmea-navsat-driver, gps-common, nmea-msgs, libgtsam-dev (borglab PPA).

## Run

`roslaunch loam_velodyne loam_velodyne_utbm.launch bag:=...` (plays at -r 0.1, opens rviz),
`roslaunch lego_loam lego_loam_utbm.launch bag:=...` (1x), `roslaunch launch/utbm_dataset_play.launch bag:=...`.

## Docker (replication)

Untracked files added for the OSRR replication: `Dockerfile`, `docker/fetch_data.sh`, `docker/demo/*`.

```
docker/fetch_data.sh /path/to/data            # ~640 MiB: head of the 2018-07-19 non-image bag + index tail
docker build --progress=plain -t osrr/epan-utbm__utbm_robocar_dataset:demo .
docker run --rm --name osrr_utbm -e ROS_DOMAIN_ID=252 -v /path/to/data:/data osrr/epan-utbm__utbm_robocar_dataset:demo
```

- Base `osrf/ros:melodic-desktop-full`; ROS apt key refreshed (expired 2025); GTSAM from ppa:borglab/gtsam-release-4.0.
- `run_demo.sh`: (1) whole-sequence per-topic rates from the bag index vs. paper Fig. 4; (2) headless playback with
  `docker/demo/utbm_play_headless.launch` (the dataset launch file without rviz/cameras/ibeo tools) and live rate
  check of raw + derived topics; (3) loam_velodyne on the first `SEG_SECONDS` (180) s at `LOAM_RATE` (0.25),
  recorded `/aft_mapped_to_init` vs. GNSS `/odom` (UTM), rigid Umeyama alignment, ATE; repo result files evaluated
  on the same fraction of the sequence; (4) `RUN_LEGO=1` adds LeGO-LOAM at 1x. Ends with `[demo] RESULT: PASS|FAIL`;
  outputs in `/data/out`.
- ROS 1 master on port 11552 (`ROS_MASTER_URI`). CPU only.

<!-- osrr-prebuilt-image -->
- Prebuilt image (instead of building): the fork's GitHub Actions workflow (`.github/workflows/osrr-docker.yml`)
  builds this Dockerfile on every push to `osrr-replication` and publishes it as a public package (linux/amd64):
  `docker pull ghcr.io/opensourceroboticsrepos/epan-utbm__utbm_robocar_dataset:demo`
  `docker tag ghcr.io/opensourceroboticsrepos/epan-utbm__utbm_robocar_dataset:demo osrr/epan-utbm__utbm_robocar_dataset:demo`
  then use the same `docker run` command as above. The demo itself still runs locally (data/GPU as noted above).
