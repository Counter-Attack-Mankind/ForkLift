# 叉车 ROS 项目速读提示词

把下面整段复制给 GPT/其他 AI，可以让它快速理解本项目。

---

你现在要帮助我读一个 ROS1 Noetic 叉车多车仿真/实车项目。请先按下面信息建立上下文，再回答我的问题。

## 1. 项目一句话说明

这是一个 ROS1/catkin 工作区，用于小型仓储场景里的叉车路径规划、多车交通协调、RViz 仿真显示，以及可选的实车动捕定位和底盘控制。

核心链路：

```text
地图建模 -> 路径生成 -> 多车任务分配 -> 多车交通规则 -> RViz 显示
```

实车链路：

```text
Nokov/VRPN 动捕 -> /object
-> multi_vehicle_patrol_node
-> /traj_i + /coord_speed_i
-> pure_pursuit 或 lqr_controller
-> /chassis
-> chassis_node
-> 实车底盘
```

## 2. 工作区结构

真正 ROS 工作区结构大致是：

```text
forklift_ws/
  src/
    forklift_map/
    forklift_planner/
    experiment/
      sandbox_msgs/
      pure_pursuit/
      lqr_controller/
      chassis/
      nokov_localization/
      vrpn_client_ros/
```

其中：

```text
forklift_map
  地图包，生成仓库、货架、货位、道路，并发布 RViz marker。

forklift_planner
  规划包，负责单车路径、双车仿真、多车巡航、多车规则、实车协调。

experiment/sandbox_msgs
  自定义 ROS 消息包，定义 Trajectory、TrajectoryPoint、AprilObject、ChassisCommand。

experiment/pure_pursuit
  纯跟踪控制器。

experiment/lqr_controller
  LQR 控制器。

experiment/chassis
  实车底盘通信。

experiment/nokov_localization
  动捕数据转 /object。

experiment/vrpn_client_ros
  VRPN 动捕客户端。
```

## 3. 最重要的 launch

目录：

```text
src/forklift_planner/launch/
```

### `simulation.launch`

单车 RViz 仿真。

启动：

```text
forklift_map/map_node
forklift_planner/planner_node
rviz
```

命令：

```bash
roslaunch forklift_planner simulation.launch
```

### `two_vehicle_sim.launch`

双车仿真。

启动：

```text
forklift_map/map_node
forklift_planner/two_vehicle_sim_node
rviz
```

默认两车：

```text
A: slot 0 -> slot 67
B: slot 67 -> slot 0
```

命令：

```bash
roslaunch forklift_planner two_vehicle_sim.launch
```

### `multi_vehicle_patrol.launch`

多车 RViz 仿真主入口。

启动：

```text
forklift_map/map_node
forklift_planner/multi_vehicle_patrol_node
rviz
```

命令：

```bash
roslaunch forklift_planner multi_vehicle_patrol.launch
```

当前文件内容大致：

```xml
<launch>
  <param name="/use_sim_time" value="false"/>

  <rosparam command="load" file="$(find forklift_map)/config/map_param.yaml" />
  <rosparam command="load" file="$(find forklift_planner)/config/planner_param.yaml" />

  <node pkg="forklift_map" type="map_node" name="forklift_map" output="screen" />

  <node pkg="forklift_planner"
        type="multi_vehicle_patrol_node"
        name="multi_vehicle_patrol_node"
        output="screen" />

  <node pkg="rviz" type="rviz" name="rviz"
        args="-d $(find forklift_map)/config/forklift.rviz"
        required="false">
    <env name="LIBGL_ALWAYS_SOFTWARE" value="1"/>
    <env name="QT_X11_NO_MITSHM" value="1"/>
  </node>
</launch>
```

### `multi_vehicle_batch.launch`

无 RViz 快速批处理测试。

启动：

```text
forklift_planner/multi_vehicle_patrol_node
```

不启动 RViz，不按真实时间慢慢跑。

命令：

```bash
roslaunch forklift_planner multi_vehicle_batch.launch minutes:=120
```

如果最后出现：

```text
REQUIRED process ... has died!
process has finished cleanly
```

通常不是错误，而是 batch 跑完后正常退出，因为 launch 里节点设置了 `required="true"`。

### `realbridge_exp.launch`

实车实验入口。

启动：

```text
VRPN 动捕
nokov_localization_v2.py
chassis_node
forklift_map/map_node
rviz
multi_vehicle_patrol_node，real_mode=true
多个 one_controller.launch
```

命令示例：

```bash
roslaunch forklift_planner realbridge_exp.launch server:=10.1.1.198 veh_count:=8 controller:=pp
```

### `one_controller.launch`

单车控制器，被实车 launch 调用。

根据参数选择：

```text
controller:=pp  -> pure_pursuit_node
controller:=lqr -> lqr_controller_node
```

## 4. 参数文件

### 地图参数

文件：

```text
src/forklift_map/config/map_param.yaml
```

主要参数：

```yaml
field_width:  2.500
field_height: 4.500
vehicle_length:  0.211
vehicle_width:   0.191
wheel_base:       0.143
max_steer_angle:  0.50
max_steer_rate:   0.25
turn_speed:       0.20
path_resolution:  0.01
frame_id: "map"
```

作用：定义场地大小、货架/走廊布局、叉车尺寸和运动学参数。

### 规划参数

文件：

```text
src/forklift_planner/config/planner_param.yaml
```

重点：

```yaml
vehicle_speed: 0.20
update_rate: 10.0
turn_model: "clothoid"
terminal_docking_mode: "auto"

multi_vehicle:
  vehicle_count: 8
  start_slots:  [38, 20, 36, 34, 56, 39, 57, 37]
  target_slots: [ 9, 10,  8,  7, 40, 55, 42, 53]
  randomize_start: false
  simple_forward_demo: true
  real_mode: false
  nominal_speed: 0.20
  max_speed: 0.26
  conflict_margin: 0.04
  enable_priority_tiebreak: true
  enable_deadlock_recovery: true
```

仿真时应保持：

```yaml
real_mode: false
```

## 5. 核心 topic

```text
/forklift_map/markers
  map_node 发布，RViz 显示地图。

/forklift_planner/markers
  planner_node 或 multi_vehicle_patrol_node 发布，RViz 显示路径、车辆、冲突等。

/move_base_simple/goal
  RViz 给单车 planner_node 的目标点。

/initialpose
  RViz 给单车 planner_node 的初始位姿。

/object
  动捕定位输出，实车控制器和 real_mode 多车节点订阅。

/traj_0 ... /traj_7
  multi_vehicle_patrol_node 在实车模式下发布给每台车的轨迹。

/coord_speed_0 ... /coord_speed_7
  multi_vehicle_patrol_node 在实车模式下发布给每台车的协调速度。

/chassis
  控制器发布给 chassis_node 的底盘命令。
```

## 6. 核心代码文件

### 地图包

```text
src/forklift_map/include/forklift_map/map_types.h
  定义 Slot、ShelfBlock、RoadSegment 等地图类型。

src/forklift_map/include/forklift_map/map_param.h
  从 ROS 参数服务器读取 map_param.yaml。

src/forklift_map/include/forklift_map/forklift_map.h
  ForkliftMap 对外接口：slots(), shelf_blocks(), road_segments()。

src/forklift_map/src/forklift_map.cpp
  根据参数生成货架、货位、道路。

src/forklift_map/src/map_node.cpp
  把地图转换成 visualization_msgs::MarkerArray 并发布 /forklift_map/markers。
  为了 WSL/RViz 稳定，地图 marker 可周期性重发。
```

### 规划包

```text
src/forklift_planner/include/forklift_planner/planner_param.h
  读取 planner_param.yaml。

src/forklift_planner/include/forklift_planner/path_generator.h
  路径生成器接口。定义 RoughWp、RoughPath、WpType。

src/forklift_planner/src/path_generator.cpp
  路径生成主流程。

src/forklift_planner/src/path_generator_route.cpp
  路由选择，例如走哪条走廊。

src/forklift_planner/src/path_generator_internal.cpp
  具体几何拼接、转弯、倒车等。

src/forklift_planner/src/planner_node.cpp
  单车 RViz 仿真节点。

src/forklift_planner/src/two_vehicle_sim_node.cpp
  双车仿真节点。

src/forklift_planner/src/multi_vehicle_patrol_node.cpp
  多车仿真和实车协调主节点，最核心也最大。
```

### 多车模块

```text
src/forklift_planner/include/forklift_planner/multi_vehicle/vehicle_agent.h
  一台车的状态结构，包括 mode、action、current_slot、target_slot、track、path_s、wait_time 等。

src/forklift_planner/src/multi_vehicle/path_track.cpp
  按路径距离 s 查询车辆位置和路径段类型。

src/forklift_planner/src/multi_vehicle/footprint.cpp
  计算车身矩形足迹，判断车身重叠。

src/forklift_planner/src/multi_vehicle/task_allocator.cpp
  任务分配、目标选择、路径合法性过滤、必要时重规划。

src/forklift_planner/src/multi_vehicle/traffic_resource_map.cpp
  把道路、瓶颈、货位附近区域抽象为交通资源。

src/forklift_planner/src/multi_vehicle/rule_engine.cpp
  多车交通规则核心，决定 STOP/CREEP/YIELD/NOMINAL/BOOST。

src/forklift_planner/src/multi_vehicle/marker_publisher.cpp
  多车 RViz 可视化。
```

## 7. 关键类型

### 路径点

```cpp
enum class WpType { FORWARD, REVERSE };

struct RoughWp {
    double x;
    double y;
    double theta;
    WpType type;
};

using RoughPath = std::vector<RoughWp>;
```

含义：

```text
x, y
  地图坐标。

theta
  车头朝向。

type
  当前路径段是前进还是倒车。
```

### 多车动作

常见动作：

```text
STOP
  停车。

CREEP
  慢行。

YIELD
  让行。

NOMINAL
  正常速度。

BOOST
  加速通过。
```

### 多车模式

常见模式：

```text
NEED_TASK
  需要分配任务。

ACTIVE
  正在执行任务。

DWELL
  到达目标后停留。
```

## 8. 推荐阅读顺序

如果我要一步一步读代码，请引导我按这个顺序：

```text
1. 叉车ROS系统操作手册.md
2. src/forklift_planner/launch/multi_vehicle_patrol.launch
3. src/forklift_map/config/map_param.yaml
4. src/forklift_planner/config/planner_param.yaml
5. src/forklift_map/include/forklift_map/map_types.h
6. src/forklift_map/include/forklift_map/map_param.h
7. src/forklift_map/include/forklift_map/forklift_map.h
8. src/forklift_map/src/forklift_map.cpp
9. src/forklift_map/src/map_node.cpp
10. src/forklift_planner/include/forklift_planner/path_generator.h
11. src/forklift_planner/src/path_generator.cpp
12. src/forklift_planner/src/path_generator_route.cpp
13. src/forklift_planner/src/path_generator_internal.cpp
14. src/forklift_planner/src/planner_node.cpp
15. src/forklift_planner/src/two_vehicle_sim_node.cpp
16. src/forklift_planner/include/forklift_planner/multi_vehicle/vehicle_agent.h
17. src/forklift_planner/src/multi_vehicle/path_track.cpp
18. src/forklift_planner/src/multi_vehicle/footprint.cpp
19. src/forklift_planner/src/multi_vehicle/task_allocator.cpp
20. src/forklift_planner/src/multi_vehicle/traffic_resource_map.cpp
21. src/forklift_planner/src/multi_vehicle/rule_engine.cpp
22. src/forklift_planner/src/multi_vehicle/marker_publisher.cpp
23. src/forklift_planner/src/multi_vehicle_patrol_node.cpp
```

## 9. 常见问题背景

### WSL 上 RViz 地图突然消失

现象：

```text
RViz 的 ROS elapsed time 突然变 0
地图消失
但 rosnode list、rostopic list 都正常
rostopic echo -n 1 /forklift_map/markers 也有数据
```

原因通常是 WSLg 的 D3D12/OpenGL 转译层导致 RViz/OGRE 显示缓存 reset。ROS 数据没丢，是 RViz 显示层清了。

缓解方式：

```xml
<env name="LIBGL_ALWAYS_SOFTWARE" value="1"/>
<env name="QT_X11_NO_MITSHM" value="1"/>
```

并让 map_node 周期性重发 `/forklift_map/markers`。

### batch launch 显示 REQUIRED process died

如果日志里有：

```text
REQUIRED process [multi_vehicle_patrol_node-2] has died!
process has finished cleanly
```

并且前面有：

```text
[batch] 72000/72000 ticks
[batch] 汇总 ... 碰撞(hard_guard)事件=0
```

这不是错误，是批处理跑完正常退出。

### 仿真最小需要保留的包

为了只跑仿真，最少保留：

```text
src/forklift_map
src/forklift_planner
src/experiment/sandbox_msgs
```

实车相关包可以用 `CATKIN_IGNORE` 临时禁用：

```text
src/experiment/vrpn_client_ros
src/experiment/nokov_localization
src/experiment/chassis
src/experiment/lqr_controller
src/experiment/pure_pursuit
```

注意：不要禁用 `sandbox_msgs`，因为 `forklift_planner` 依赖它。

## 10. 你回答我时的要求

当我问代码问题时，请：

1. 先说明这个文件/模块在系统中的位置。
2. 再解释它和哪些节点、topic、参数有关。
3. 如果涉及运行，请给出具体 `roslaunch` 或 `rostopic` 命令。
4. 如果涉及修改，请告诉我应该改哪个文件、哪个函数、为什么。
5. 我是 ROS 新手，请用通俗语言解释，不要默认我懂 catkin、topic、launch、MarkerArray。

---

以上是项目上下文。请基于这些信息帮助我阅读和修改这个项目。

