#!/usr/bin/env python
"""Record the lidar odometry (/aft_mapped_to_init) and the GNSS UTM odometry (/odom) with header stamps.
Usage: traj_recorder.py <out_prefix>  -> <prefix>_est.csv, <prefix>_gps.csv (t x y z [status])."""
import sys, rospy
from nav_msgs.msg import Odometry
from sensor_msgs.msg import NavSatFix
pre = sys.argv[1]
fe = open(pre + '_est.csv', 'w'); fg = open(pre + '_gps.csv', 'w')
last_status = [-9]
def est(m):
    p = m.pose.pose.position
    fe.write('%.6f %.4f %.4f %.4f\n' % (m.header.stamp.to_sec(), p.x, p.y, p.z)); fe.flush()
def gps(m):
    p = m.pose.pose.position
    fg.write('%.6f %.4f %.4f %.4f %d\n' % (m.header.stamp.to_sec(), p.x, p.y, p.z, last_status[0])); fg.flush()
def fix(m):
    last_status[0] = m.status.status
rospy.init_node('traj_recorder')
rospy.Subscriber('/aft_mapped_to_init', Odometry, est, queue_size=100)
rospy.Subscriber('/odom', Odometry, gps, queue_size=100)
rospy.Subscriber('/fix', NavSatFix, fix, queue_size=100)
rospy.spin()
fe.close(); fg.close()
