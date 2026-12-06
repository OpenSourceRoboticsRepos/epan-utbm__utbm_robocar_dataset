# OSRR replication: EU Long-term Dataset with Multiple Sensors for Autonomous Driving (IROS 2020)
# Repo: https://github.com/epan-utbm/utbm_robocar_dataset (branch baselines)
#
# ROS Melodic image with the dataset's playback dependencies (velodyne_pointcloud, nmea_navsat_driver,
# gps_common, the repo's magellan_proflex500 driver) and two of the paper's lidar-odometry baselines
# built from the repo: loam_velodyne and LeGO-LOAM (GTSAM 4.0 from the borglab PPA). CPU only.
#
# Build:
#   docker build --progress=plain -t osrr/epan-utbm__utbm_robocar_dataset:demo .
#
# Data (no account needed): the first 1 GiB of the 2018-07-19 non-image rosbag (the sequence the
# paper/repo use for the baselines; full file 3.1 GB) plus its index tail, fetched with HTTP Range:
#   docker/fetch_data.sh /data/ecervera/replication_scratch/epan-utbm__utbm_robocar_dataset/data
#
# Run (headless; prints "[demo] RESULT: PASS|FAIL"):
#   docker run --rm --name osrr_utbm -e ROS_DOMAIN_ID=252 -e ROS_MASTER_URI=http://localhost:11552 \
#     -v <data dir>:/data osrr/epan-utbm__utbm_robocar_dataset:demo
# Env knobs: SEG_SECONDS (LOAM segment length, default 150), LOAM_RATE (rosbag play rate, default 0.25),
#   RUN_LEGO=1 (also run LeGO-LOAM at 1x), RATE_SECONDS (topic-rate check window, default 30).
FROM osrf/ros:melodic-desktop-full

SHELL ["/bin/bash", "-c"]
ENV DEBIAN_FRONTEND=noninteractive

# The ROS 1 apt key expired in 2025: install the current key and point apt at the packages.ros.org
# melodic repo (the snapshot source list of the base image is dropped).
RUN rm -f /etc/apt/sources.list.d/*.list \
 && apt-get update || true; \
    apt-get install -y --no-install-recommends curl ca-certificates gnupg software-properties-common \
 && curl -sSL https://raw.githubusercontent.com/ros/rosdistro/master/ros.key -o /usr/share/keyrings/ros-archive-keyring.gpg \
 && echo "deb [signed-by=/usr/share/keyrings/ros-archive-keyring.gpg] http://packages.ros.org/ros/ubuntu bionic main" > /etc/apt/sources.list.d/ros1.list \
 && add-apt-repository -y ppa:borglab/gtsam-release-4.0 \
 && apt-get update && apt-get install -y --no-install-recommends \
      ros-melodic-velodyne-pointcloud ros-melodic-nmea-navsat-driver ros-melodic-gps-common \
      ros-melodic-nmea-msgs libgtsam-dev libgtsam-unstable-dev python-numpy \
 && rm -rf /var/lib/apt/lists/*

# Catkin workspace: the repo root is itself a (meta) package, so catkin would not descend into it;
# copy the sub-packages that the baselines need. LeGO-LOAM's transformFusion lacks a dependency on the
# generated cloud_msgs headers (upstream says catkin_make -j1): generate the messages first.
WORKDIR /catkin_ws/src
COPY baselines/loam_velodyne loam_velodyne
COPY baselines/LeGO-LOAM/LeGO-LOAM lego_loam
COPY baselines/LeGO-LOAM/cloud_msgs cloud_msgs
COPY drivers/magellan_proflex500 magellan_proflex500
COPY baselines/results /opt/utbm/results
COPY launch /opt/utbm/launch
# loam_velodyne adds -march=native; with the distro PCL (built without it) Eigen alignment differs and
# multiScanRegistration segfaults on the first cloud (exit -11): drop the flag in the image copy.
RUN sed -i 's/^add_definitions( -march=native )/# &/' loam_velodyne/CMakeLists.txt
WORKDIR /catkin_ws
RUN source /opt/ros/melodic/setup.bash \
 && catkin_make -DCMAKE_BUILD_TYPE=Release -DCATKIN_ENABLE_TESTING=OFF -j3 cloud_msgs_generate_messages \
 && catkin_make -DCMAKE_BUILD_TYPE=Release -DCATKIN_ENABLE_TESTING=OFF -j3 2>&1 | tail -n 40 \
 && test -x devel/lib/loam_velodyne/laserMapping && test -x devel/lib/lego_loam/mapOptmization

COPY docker/demo /opt/utbm/demo
RUN chmod +x /opt/utbm/demo/*.sh /opt/utbm/demo/*.py
ENV ROS_MASTER_URI=http://localhost:11552
CMD ["/opt/utbm/demo/run_demo.sh"]
