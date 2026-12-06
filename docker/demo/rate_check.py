#!/usr/bin/env python
"""Measure message rates (in bag/sim time) of raw and derived topics while the bag plays.
Usage: rate_check.py <seconds> <out.txt>.  Compares with the rates in Fig. 4 of the paper."""
import sys, rospy, threading
from rospy.msg import AnyMsg
from sensor_msgs.msg import PointCloud2

# topic -> (paper rate Hz or None, description)
TOPICS = [
    ('/hdl32e_left/velodyne_packets',  10.0, 'Velodyne HDL-32E left (raw packets)'),
    ('/hdl32e_right/velodyne_packets', 10.0, 'Velodyne HDL-32E right (raw packets)'),
    ('/hdl32e_left/velodyne_points',   10.0, 'left cloud (velodyne_pointcloud, launch file)'),
    ('/hdl32e_right/velodyne_points',  10.0, 'right cloud (velodyne_pointcloud, launch file)'),
    ('/cloud',                         12.5, 'ibeo LUX 4L point cloud'),
    ('/objects',                       12.5, 'ibeo LUX objects'),
    ('/scan',                          50.0, 'SICK LMS100'),
    ('/imu/data',                     100.0, 'Xsens MTi-28A'),
    ('/nmea_sentence',                 15.0, 'Magellan ProFlex 500 NMEA'),
    ('/fix',                           None, 'NavSatFix (nmea_topic_driver, launch file)'),
    ('/odom',                          None, 'UTM odometry (gps_common, launch file)'),
]
stamps = dict((t, []) for t, _, _ in TOPICS)
npts = {'/hdl32e_left/velodyne_points': [], '/hdl32e_right/velodyne_points': []}
lock = threading.Lock()

WIN = [None, None]   # measurement window in sim time (messages received before the clock starts are ignored)

def inwin():
    t = rospy.get_time()
    return WIN[0] is not None and WIN[0] <= t <= WIN[1], t

def cb(msg, topic):
    ok, t = inwin()
    if ok:
        with lock:
            stamps[topic].append(t)

def cb_pc(msg, topic):
    ok, t = inwin()
    if ok:
        with lock:
            stamps[topic].append(t); npts[topic].append(msg.width * msg.height)

rospy.init_node('rate_check')
for t, _, _ in TOPICS:
    if t in npts:
        rospy.Subscriber(t, PointCloud2, cb_pc, t, queue_size=50)
    else:
        rospy.Subscriber(t, AnyMsg, cb, t, queue_size=200)
dur = float(sys.argv[1])
while rospy.get_time() == 0 and not rospy.is_shutdown():
    __import__('time').sleep(0.05)
t0 = rospy.get_time() + 1.0
WIN[0], WIN[1] = t0, t0 + dur
while rospy.get_time() < t0 + dur and not rospy.is_shutdown():
    __import__('time').sleep(0.1)
ok = True
lines = ['%-32s %8s %8s %6s  %s' % ('topic', 'measured', 'paper', 'msgs', 'description')]
with lock:
    for t, ref, desc in TOPICS:
        s = stamps[t]
        hz = (len(s) - 1) / (s[-1] - s[0]) if len(s) > 2 and s[-1] > s[0] else 0.0
        mark = ''
        if ref is not None:
            good = abs(hz - ref) <= 0.1 * ref
            mark = 'OK' if good else 'MISMATCH'
            ok = ok and good
        elif hz <= 0:
            mark = 'MISSING'; ok = False
        lines.append('%-32s %8.2f %8s %6d  %s %s' % (t, hz, '-' if ref is None else '%.1f' % ref, len(s), desc, mark))
    for t, n in sorted(npts.items()):
        if n:
            lines.append('%s: %.0f points/scan on average' % (t, sum(n) / float(len(n))))
lines.append('RATE_CHECK: %s' % ('OK' if ok else 'FAIL'))
open(sys.argv[2], 'w').write('\n'.join(lines) + '\n')
print('\n'.join(lines))
