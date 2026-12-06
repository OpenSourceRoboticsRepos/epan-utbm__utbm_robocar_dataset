#!/bin/bash
# Headless demo for the EU Long-term Dataset (IROS 2020) replication. Expects in /data (see docker/fetch_data.sh):
#   utbm_20180719_noimage_head.bag  (first part of the 2018-07-19 non-image bag, truncated -> reindexed here)
#   index_tail.bin                  (index section of the full bag)
# 1) per-topic rates of the whole 926 s sequence from the bag index vs. the paper (Fig. 4)
# 2) live playback with the dataset launch file (headless): rates of raw + derived topics (clouds, fix, odom)
# 3) loam_velodyne baseline (repo fork, HDL-32E left) on the first SEG_SECONDS s, evaluated against GPS-RTK
#    and compared with the repo's published loam_velodyne_20180719.txt on the same part of the sequence
# 4) optional (RUN_LEGO=1): LeGO-LOAM baseline at 1x on the same segment
set -u
source /opt/ros/melodic/setup.bash; source /catkin_ws/devel/setup.bash
SEG_SECONDS=${SEG_SECONDS:-180}; LOAM_RATE=${LOAM_RATE:-0.25}; RATE_SECONDS=${RATE_SECONDS:-30}; RUN_LEGO=${RUN_LEGO:-0}
D=/opt/utbm/demo; RES=/opt/utbm/results; OUT=${OUT:-/data/out}; mkdir -p $OUT
RAW=/data/utbm_20180719_noimage_head.bag; BAG=/data/indexed/utbm_20180719_noimage_head.bag
export ROS_MASTER_URI=${ROS_MASTER_URI:-http://localhost:11552}; PORT=${ROS_MASTER_URI##*:}
FULL_DURATION=926.7
fail() { echo "[demo] $*"; echo "[demo] RESULT: FAIL"; kill $(jobs -p) 2>/dev/null; exit 1; }
[ -f "$RAW" ] || [ -f "$BAG" ] || fail "missing $RAW (run docker/fetch_data.sh <dir> and mount <dir> as /data)"

echo "[demo] === 1) whole-sequence topic rates from the bag index (2018-07-19, non-image bag) ==="
python $D/baginfo_tail.py /data/index_tail.bin | tee $OUT/full_sequence_rates.txt

if [ ! -f "$BAG" ]; then
  echo "[demo] reindexing the truncated bag (rosbag reindex) ..."
  mkdir -p /data/indexed && rosbag reindex --output-dir=/data/indexed "$RAW" >/dev/null || fail "rosbag reindex failed"
fi
rosbag info "$BAG" | tee $OUT/segment_bag_info.txt | head -32

roscore -p $PORT >/tmp/roscore.log 2>&1 &
for i in $(seq 30); do rosparam list >/dev/null 2>&1 && break; sleep 1; done

echo "[demo] === 2) playback with the dataset launch file (headless), ${RATE_SECONDS} s at 1x ==="
roslaunch /opt/utbm/demo/utbm_play_headless.launch >$OUT/play_launch.log 2>&1 &
LPID=$!; sleep 6
python $D/rate_check.py $RATE_SECONDS $OUT/rates_live.txt &
RPID=$!; sleep 2
rosbag play --clock -q -s 10 -u $((RATE_SECONDS+5)) "$BAG" >/dev/null 2>&1
wait $RPID; kill -INT $LPID; wait $LPID 2>/dev/null; sleep 2
RATES_OK=$(grep -q "RATE_CHECK: OK" $OUT/rates_live.txt && echo 1 || echo 0)

echo "[demo] === 3) loam_velodyne baseline: first ${SEG_SECONDS} s of 2018-07-19 at rate ${LOAM_RATE} (upstream launch uses 0.1) ==="
uptime
rosparam set /use_sim_time true
roslaunch /opt/utbm/demo/loam_velodyne_headless.launch >$OUT/loam_launch.log 2>&1 &
LPID=$!; sleep 6
python $D/traj_recorder.py $OUT/loam >/dev/null 2>&1 &
TPID=$!; sleep 2
T0=$(date +%s)
rosbag play --clock -q -r $LOAM_RATE -u $SEG_SECONDS "$BAG" /imu/data:=/imu_not_working_for_loam >/dev/null 2>&1
sleep 10; kill -INT $TPID $LPID; wait $TPID $LPID 2>/dev/null
echo "[demo] loam wall time: $(( $(date +%s) - T0 )) s"
python $D/eval_traj.py run $OUT/loam_est.csv $OUT/loam_gps.csv $SEG_SECONDS | tee $OUT/loam_eval.txt
FRAC=$(python -c "print(min(1.0, $SEG_SECONDS/$FULL_DURATION))")
for f in loam_velodyne/loam_velodyne_20180719 lego_loam/lego_loam_20180719; do
  python $D/eval_traj.py ref $RES/$f.txt $RES/ground_truth/GPS-RTK-20180719.txt $FRAC
  python $D/eval_traj.py ref $RES/$f.txt $RES/ground_truth/GPS-RTK-20180719.txt 1
done | tee $OUT/repo_results_eval.txt

if [ "$RUN_LEGO" = 1 ]; then
  echo "[demo] === 4) LeGO-LOAM baseline: first ${SEG_SECONDS} s at 1x (real time, as upstream) ==="
  uptime
  roslaunch /opt/utbm/demo/lego_loam_headless.launch >$OUT/lego_launch.log 2>&1 &
  LPID=$!; sleep 6
  python $D/traj_recorder.py $OUT/lego >/dev/null 2>&1 &
  TPID=$!; sleep 2
  rosbag play --clock -q -r 1 -u $SEG_SECONDS "$BAG" /imu/data:=/imu_not_use /tf:=/tf_not_use >/dev/null 2>&1
  sleep 10; kill -INT $TPID $LPID; wait $TPID $LPID 2>/dev/null
  python $D/eval_traj.py run $OUT/lego_est.csv $OUT/lego_gps.csv $SEG_SECONDS | tee $OUT/lego_eval.txt
fi
kill %1 2>/dev/null
chown -R $(stat -c %u:%g /data) $OUT /data/indexed 2>/dev/null || true

read ATE LEN COV < <(sed -n 's/^EVAL_RESULT ate=\([^ ]*\) length=\([^ ]*\) coverage=\(.*\)$/\1 \2 \3/p' $OUT/loam_eval.txt)
[ -n "${ATE:-}" ] || fail "no LOAM trajectory evaluated"
LOAM_OK=$(python -c "print(1 if $COV >= 0.8 and $ATE / $LEN < 0.02 else 0)")
echo "[demo] rates vs paper: $([ $RATES_OK = 1 ] && echo OK || echo MISMATCH); loam_velodyne: ATE_RMSE=${ATE} m over ${LEN} m (coverage ${COV})"
if [ "$RATES_OK" = 1 ] && [ "$LOAM_OK" = 1 ]; then echo "[demo] RESULT: PASS"; else echo "[demo] RESULT: FAIL"; exit 1; fi
