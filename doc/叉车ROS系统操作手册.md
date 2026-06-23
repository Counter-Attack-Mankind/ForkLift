# 叉车 ROS 系统操作手册

本文档面向刚接触 ROS 和本项目的新手。你可以把它当作“地图”：先知道每个文件夹是干什么的，再知道运行时数据怎么流动，最后知道要改功能时该去哪里改。

## 1. 这个项目是做什么的

这个工作区实现的是一个小型仓储场景里的叉车系统，核心目标是：

1. 在 RViz 中显示仓库地图、货架、货位、道路和叉车。
2. 根据起点货位和目标货位生成叉车可以行驶的路径。
3. 支持单车路径演示、双车冲突演示、多车巡航仿真。
4. 支持多台叉车之间的交通协调，例如等待、让行、低速通过、避免碰撞。
5. 支持实车实验：动捕定位给出车辆位置，规划节点发轨迹和速度，控制器控制底盘运动。

一句话概括：

```text
地图建模 -> 路径规划 -> 多车协调 -> 控制器跟踪 -> 底盘执行
```

## 2. 先认识 ROS 里的几个概念

如果你完全没用过 ROS，先看这一节。

### 2.1 工作区 workspace

ROS 工程通常放在一个工作区里。你的项目当前结构是：

```text
forklift_ws/
  src/
    forklift_map/
    forklift_planner/
    experiment/
```

注意：你当前外层目录也是 `forklift_ws`，真正的 ROS 工作区在：

```text
d:\desktop\叉车\demo\forklift_ws\forklift_ws
```

真正的源码目录是：

```text
d:\desktop\叉车\demo\forklift_ws\forklift_ws\src
```

### 2.2 package 功能包

ROS 里一个功能包就是一个小模块。比如：

```text
forklift_map      地图包
forklift_planner  规划包
pure_pursuit      纯跟踪控制器包
chassis           底盘包
```

每个功能包一般都有：

```text
package.xml       包信息和依赖
CMakeLists.txt    编译规则
src/              源码
include/          头文件
launch/           启动文件
config/           参数文件
```

### 2.3 node 节点

节点是 ROS 里真正运行起来的程序。比如：

```text
map_node
planner_node
multi_vehicle_patrol_node
pure_pursuit_node
chassis_node
```

你可以把节点理解成一个正在运行的小程序。

### 2.4 topic 话题

话题是节点之间传消息的管道。比如：

```text
/forklift_map/markers       地图可视化
/forklift_planner/markers   规划和车辆可视化
/object                     动捕定位输出的车辆位姿
/traj_0                     第 0 台车的轨迹
/coord_speed_0              第 0 台车的协调速度
/chassis                    控制器发给底盘的命令
```

一个节点可以发布 topic，也可以订阅 topic。

### 2.5 launch 文件

`.launch` 文件用于一次性启动多个节点，并加载参数。

例如：

```bash
roslaunch forklift_planner multi_vehicle_patrol.launch
```

这条命令会启动地图节点、多车规划节点和 RViz。

### 2.6 yaml 参数文件

`.yaml` 文件保存参数，便于不用改代码就调整系统行为。

比如：

```text
forklift_map/config/map_param.yaml
forklift_planner/config/planner_param.yaml
```

里面会写场地大小、车体尺寸、速度、车辆数量、起点终点等。

## 3. 总体目录结构

项目源码大致如下：

```text
forklift_ws/
  doc/
    多叉车固定路径下的局部交通规则设计.pptx

  src/
    forklift_map/
      config/
      include/
      launch/
      src/
      CMakeLists.txt
      package.xml

    forklift_planner/
      config/
      include/
      launch/
      src/
      CMakeLists.txt
      package.xml

    experiment/
      sandbox_msgs/
      pure_pursuit/
      lqr_controller/
      chassis/
      nokov_localization/
      vrpn_client_ros/
      third_party/
```

可以按三大部分理解：

```text
forklift_map
  负责地图

forklift_planner
  负责路径、多车调度、仿真和实车协调

experiment
  负责消息、控制器、底盘、动捕定位等实验/实车相关功能
```

## 4. 系统运行时的数据流

### 4.1 仿真模式

仿真模式不需要真实叉车，不需要动捕。大致流程是：

```text
map_param.yaml
  -> forklift_map/map_node
  -> /forklift_map/markers
  -> RViz 显示地图

planner_param.yaml
  -> forklift_planner/multi_vehicle_patrol_node
  -> 生成多车任务和路径
  -> 运行交通规则
  -> /forklift_planner/markers
  -> RViz 显示车辆、路径、冲突信息
```

### 4.2 实车模式

实车模式会接入动捕、控制器和底盘：

```text
VRPN/Nokov 动捕
  -> nokov_localization_v2.py
  -> /object
  -> multi_vehicle_patrol_node
  -> /traj_i + /coord_speed_i
  -> pure_pursuit_node 或 lqr_controller_node
  -> /chassis
  -> chassis_node
  -> 实车底盘
```

其中 `i` 是车辆编号，例如：

```text
/traj_0
/traj_1
/traj_2

/coord_speed_0
/coord_speed_1
/coord_speed_2
```

## 5. `forklift_map` 地图功能包

路径：

```text
src/forklift_map
```

作用：定义仓库地图、货架、货位、道路，并发布 RViz 可视化。

### 5.1 重要文件

```text
forklift_map/
  package.xml
  CMakeLists.txt
  config/
    map_param.yaml
    forklift.rviz
  launch/
    map.launch
  include/
    forklift_map/
      forklift_map.h
      map_param.h
      map_types.h
      common/
  src/
    forklift_map.cpp
    map_node.cpp
    clothoid.cpp
```

### 5.2 `package.xml`

文件：

```text
src/forklift_map/package.xml
```

说明这个包叫什么、依赖哪些 ROS 包。

主要依赖：

```text
roscpp
visualization_msgs
geometry_msgs
std_msgs
tf2
```

这些依赖分别用于：

```text
roscpp              C++ 写 ROS 节点
visualization_msgs  RViz 可视化 Marker
geometry_msgs       点、姿态、四元数等几何消息
std_msgs            标准消息类型
tf2                 坐标变换相关工具
```

### 5.3 `CMakeLists.txt`

文件：

```text
src/forklift_map/CMakeLists.txt
```

这个文件告诉 catkin 如何编译地图包。

它会编译：

```text
forklift_map_lib
map_node
```

其中：

```text
forklift_map_lib  地图逻辑库
map_node          ROS 节点，负责发布地图 marker
```

### 5.4 `map_param.yaml`

文件：

```text
src/forklift_map/config/map_param.yaml
```

这是地图参数文件，里面定义了场地和叉车尺寸。

关键参数：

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

解释：

```text
field_width / field_height
  仓库地图宽度和高度，单位是米。

vehicle_length / vehicle_width
  叉车车身长度和宽度，单位是米。

wheel_base
  轴距，影响转弯半径。

max_steer_angle
  最大转向角，越大表示车能转得越急。

max_steer_rate
  最大转向角速度，影响曲率连续转弯。

path_resolution
  路径采样间距。0.01 表示大约每 1cm 采一个点。

frame_id
  ROS 坐标系名称，RViz 里一般设成 map。
```

### 5.5 `forklift.rviz`

文件：

```text
src/forklift_map/config/forklift.rviz
```

这是 RViz 的配置文件。运行 launch 时会自动加载它，让 RViz 知道显示哪些 marker。

你一般不需要手动改它，除非想改 RViz 界面显示方式。

### 5.6 `map_types.h`

文件：

```text
src/forklift_map/include/forklift_map/map_types.h
```

定义地图里的基础数据类型，例如：

```text
Slot         货位/车位
ShelfBlock   货架障碍物
RoadSegment  道路段
```

如果你想知道“一个货位有哪些字段”，就看这个文件。

### 5.7 `map_param.h`

文件：

```text
src/forklift_map/include/forklift_map/map_param.h
```

作用：从 ROS 参数服务器读取 `map_param.yaml` 里的参数，并放到 C++ 结构体里。

也就是说，代码里不是直接读 yaml 文件，而是：

```text
launch 加载 yaml -> ROS 参数服务器 -> MapParam::fromROSParam()
```

### 5.8 `forklift_map.h` 和 `forklift_map.cpp`

文件：

```text
src/forklift_map/include/forklift_map/forklift_map.h
src/forklift_map/src/forklift_map.cpp
```

作用：根据地图参数生成完整地图。

它会生成：

```text
slots()          所有货位
shelf_blocks()   所有货架障碍物
road_segments()  道路中心线
```

如果你想改货架布局、货位生成规则、道路生成规则，主要看这里。

### 5.9 `map_node.cpp`

文件：

```text
src/forklift_map/src/map_node.cpp
```

这是地图可视化节点。

它做的事情：

1. 读取地图参数。
2. 创建 `ForkliftMap`。
3. 把货架、车位、道路转换成 `visualization_msgs::MarkerArray`。
4. 发布到：

```text
/forklift_map/markers
```

RViz 订阅这个 topic 后就能看到地图。

### 5.10 `clothoid.cpp`

文件：

```text
src/forklift_map/src/clothoid.cpp
```

`clothoid` 是一种曲率连续曲线。简单理解：它让车辆转弯时不是突然从直线变成圆弧，而是更平滑地转过去。

这个项目里地图和规划都会用到转弯相关几何，所以这里提供了曲线计算工具。

## 6. `forklift_planner` 规划功能包

路径：

```text
src/forklift_planner
```

作用：路径生成、单车仿真、双车仿真、多车交通协调、实车桥接。

### 6.1 重要文件

```text
forklift_planner/
  package.xml
  CMakeLists.txt
  config/
    planner_param.yaml
  launch/
    simulation.launch
    two_vehicle_sim.launch
    multi_vehicle_patrol.launch
    multi_vehicle_batch.launch
    realbridge_exp.launch
    one_controller.launch
  include/
    forklift_planner/
      planner_param.h
      path_generator.h
      path_generator_internal.h
      common/
      multi_vehicle/
  src/
    planner_node.cpp
    two_vehicle_sim_node.cpp
    multi_vehicle_patrol_node.cpp
    path_generator.cpp
    path_generator_internal.cpp
    path_generator_route.cpp
    path_debug.cpp
    multi_vehicle/
```

### 6.2 `package.xml`

文件：

```text
src/forklift_planner/package.xml
```

说明这个包依赖：

```text
roscpp
visualization_msgs
geometry_msgs
std_msgs
forklift_map
sandbox_msgs
```

这里最重要的是：

```text
forklift_map
  规划器需要地图、货位、货架信息。

sandbox_msgs
  实车模式下要发布 Trajectory、TrajectoryPoint 等自定义消息。
```

### 6.3 `CMakeLists.txt`

文件：

```text
src/forklift_planner/CMakeLists.txt
```

它会编译以下程序：

```text
planner_node
two_vehicle_sim_node
multi_vehicle_patrol_node
path_debug
```

解释：

```text
planner_node
  单车路径规划和 RViz 交互演示。

two_vehicle_sim_node
  双车冲突仿真，用于测试两车错峰/避让。

multi_vehicle_patrol_node
  多车巡航、多车交通规则、实车桥接，最核心。

path_debug
  路径生成调试工具，一般开发者排查路径问题时用。
```

### 6.4 `planner_param.yaml`

文件：

```text
src/forklift_planner/config/planner_param.yaml
```

这是规划器和多车系统最重要的参数文件。

#### 6.4.1 单车运动参数

```yaml
vehicle_speed:    0.20
stop_duration:    2.0
wheel_base:       0.143
max_steer_angle:  0.50
max_steer_rate:   0.25
path_resolution:  0.01
turn_model:       "clothoid"
terminal_docking_mode: "auto"
update_rate:  10.0
```

解释：

```text
vehicle_speed
  默认行驶速度，单位 m/s。

stop_duration
  到达目标后停留多久。

turn_model
  转弯模型。clothoid 表示曲率连续转弯，arc 表示圆弧转弯。

terminal_docking_mode
  末端入库方式。auto 表示自动判断前进入库还是倒车入库。

update_rate
  节点更新频率。10.0 表示 10Hz，也就是每秒更新 10 次。
```

#### 6.4.2 多车参数

```yaml
multi_vehicle:
  vehicle_count: 8
  random_seed: 2026
  start_slots:  [38, 20, 36, 34, 56, 39, 57, 37]
  target_slots: [ 9, 10,  8,  7, 40, 55, 42, 53]
  randomize_start: false
  simple_forward_demo: true
  real_mode: false
```

解释：

```text
vehicle_count
  车辆数量。

start_slots
  每台车的起始货位编号。

target_slots
  每台车的目标货位编号。

randomize_start
  是否随机起点。false 表示使用上面的 start_slots。

simple_forward_demo
  是否使用简单前进演示任务。

real_mode
  是否启用实车模式。false 是仿真，true 是实车。
```

#### 6.4.3 多车速度和安全参数

```yaml
nominal_speed: 0.20
max_speed: 0.26
max_accel: 0.20
max_decel: 0.30
safety_margin: 0.00
conflict_margin: 0.04
dwell_time: 10.0
```

解释：

```text
nominal_speed
  正常速度。

max_speed
  最大速度。

max_accel / max_decel
  最大加速度和最大减速度。

safety_margin
  车身碰撞检测的安全膨胀距离。

conflict_margin
  冲突检测安全余量。

dwell_time
  车辆到达目标货位后的停留时间。
```

#### 6.4.4 多车交通规则参数

```yaml
creep_ratio: 0.25
yield_ratio: 0.50
boost_ratio: 1.20
enable_boost: true

emergency_time: 0.80
final_decision_time: 2.00
warning_time: 5.00
starvation_wait_time: 8.0
action_hold_time: 0.4
```

解释：

```text
creep_ratio
  CREEP 慢行档速度比例。

yield_ratio
  YIELD 让行档速度比例。

boost_ratio
  BOOST 加速档速度比例。

emergency_time
  冲突即将发生时的紧急时间阈值。

warning_time
  提前多远预测冲突。

starvation_wait_time
  某台车等待太久后，系统会尝试避免它一直被饿死。

action_hold_time
  动作保持时间，防止车辆每一拍在 STOP/NOMINAL 之间来回抖动。
```

### 6.5 `planner_param.h`

文件：

```text
src/forklift_planner/include/forklift_planner/planner_param.h
```

作用：读取 `planner_param.yaml` 里的参数。

如果你在 yaml 里加了新参数，一般也要在这个文件里加对应字段和读取逻辑。

### 6.6 `path_generator.h`

文件：

```text
src/forklift_planner/include/forklift_planner/path_generator.h
```

定义路径生成器的接口。

重要类型：

```cpp
enum class WpType { FORWARD, REVERSE };

struct RoughWp {
    double  x, y, theta;
    WpType type;
};

using RoughPath = std::vector<RoughWp>;
```

解释：

```text
RoughWp
  一个路径点，包含 x、y、车头朝向 theta，以及前进/倒车类型。

RoughPath
  一整条路径，由很多 RoughWp 组成。

WpType::FORWARD
  这一段是前进。

WpType::REVERSE
  这一段是倒车。
```

主要接口：

```cpp
RoughPath generate(const Slot& src, const Slot& tgt) const;

RoughPath generateFromPose(double x, double y, double theta,
                           const Slot& tgt,
                           PathGenerationInfo* info) const;
```

解释：

```text
generate
  从一个货位到另一个货位生成路径。

generateFromPose
  从任意真实位姿开始，生成到目标货位的路径。实车重规划时会用到。
```

### 6.7 路径生成实现文件

文件：

```text
src/forklift_planner/src/path_generator.cpp
src/forklift_planner/src/path_generator_internal.cpp
src/forklift_planner/src/path_generator_route.cpp
```

大致分工：

```text
path_generator.cpp
  对外主流程，负责调用内部工具生成完整路径。

path_generator_internal.cpp
  路径几何细节，例如拼接直线、转弯、倒车段等。

path_generator_route.cpp
  路由层逻辑，例如从哪条走廊走、怎么经过中心通道、怎么进目标货位。
```

如果路径形状不对，通常从这三个文件开始查。

### 6.8 `planner_node.cpp`

文件：

```text
src/forklift_planner/src/planner_node.cpp
```

作用：单车路径演示节点。

它会：

1. 读取地图和规划参数。
2. 创建 `PathGenerator`。
3. 订阅 RViz 里的目标点。
4. 生成路径。
5. 用简单速度模型让虚拟叉车沿路径运动。
6. 发布 marker 到 RViz。

订阅：

```text
/move_base_simple/goal
/goal
/initialpose
```

发布：

```text
/forklift_planner/markers
```

适合用途：

```text
检查单车路径是否能生成
检查转弯是否平滑
检查某个货位到另一个货位是否可达
```

### 6.9 `two_vehicle_sim_node.cpp`

文件：

```text
src/forklift_planner/src/two_vehicle_sim_node.cpp
```

作用：双车仿真。

启动文件里默认设置：

```xml
<param name="vehicle_a_start_slot" value="0" />
<param name="vehicle_a_target_slot" value="67" />
<param name="vehicle_b_start_slot" value="67" />
<param name="vehicle_b_target_slot" value="0" />
<param name="time_step" value="0.05" />
<param name="delay_step" value="0.10" />
<param name="safety_margin" value="0.04" />
```

意思是：

```text
A 车从 0 号货位去 67 号货位
B 车从 67 号货位去 0 号货位
```

这个节点主要用来测试两车迎面相遇时的错峰和避让。

### 6.10 `multi_vehicle_patrol_node.cpp`

文件：

```text
src/forklift_planner/src/multi_vehicle_patrol_node.cpp
```

这是整个系统最核心的文件之一。

它负责：

1. 初始化多台车。
2. 根据参数给每台车设置起点和目标。
3. 调用路径生成器生成路径。
4. 每一帧预测车辆未来运动。
5. 调用交通规则引擎处理冲突。
6. 更新每台车的位置。
7. 发布 RViz 可视化。
8. 如果是实车模式，订阅真实定位并发布轨迹和速度。

仿真模式下主要发布：

```text
/forklift_planner/markers
```

实车模式下订阅：

```text
/object
/rb_start
/estop
```

实车模式下发布：

```text
/traj_0 ... /traj_7
/coord_speed_0 ... /coord_speed_7
/coord_state_0 ... /coord_state_7
/forklift_planner/markers
```

### 6.11 `path_debug.cpp`

文件：

```text
src/forklift_planner/src/path_debug.cpp
```

这是路径生成调试程序。它不是日常运行的主节点，主要用于开发时检查路径生成器。

## 7. `forklift_planner/multi_vehicle` 多车模块

路径：

```text
src/forklift_planner/include/forklift_planner/multi_vehicle
src/forklift_planner/src/multi_vehicle
```

这个目录是多车系统的核心逻辑。

### 7.1 `vehicle_agent.h`

文件：

```text
src/forklift_planner/include/forklift_planner/multi_vehicle/vehicle_agent.h
```

定义一台车的状态。

一台车通常包含：

```text
车辆编号
当前货位
目标货位
当前模式
当前动作
当前路径
路径进度 path_s
当前速度
等待时间
任务次数
```

常见模式：

```text
NEED_TASK
  需要分配任务。

ACTIVE
  正在执行路径。

DWELL
  到达目标后停留。
```

常见动作：

```text
STOP
  停止。

CREEP
  慢行。

YIELD
  让行。

NOMINAL
  正常行驶。

BOOST
  加速。
```

### 7.2 `path_track.h/cpp`

文件：

```text
src/forklift_planner/include/forklift_planner/multi_vehicle/path_track.h
src/forklift_planner/src/multi_vehicle/path_track.cpp
```

作用：把离散路径变成可以按距离查询的轨迹。

例如一条路径总长 3 米，你可以问：

```text
s = 1.2m 的时候，车应该在哪？朝向多少？
```

这个功能在仿真推进、冲突预测、实车位置投影里都会用。

### 7.3 `footprint.h/cpp`

文件：

```text
src/forklift_planner/include/forklift_planner/multi_vehicle/footprint.h
src/forklift_planner/src/multi_vehicle/footprint.cpp
```

作用：计算车身矩形足迹，并判断两台车是否重叠。

简单理解：

```text
路径点只是一个点
真实车身是一个矩形
碰撞检测必须看矩形是否重叠
```

所以多车安全判断不能只看中心点距离，还要看车身轮廓。

### 7.4 `task_allocator.h/cpp`

文件：

```text
src/forklift_planner/include/forklift_planner/multi_vehicle/task_allocator.h
src/forklift_planner/src/multi_vehicle/task_allocator.cpp
```

作用：给车分配目标，并检查路径是否合法。

它会做：

1. 选择目标货位。
2. 调用 `PathGenerator` 生成路径。
3. 检查路径是否越界。
4. 检查路径是否撞货架。
5. 检查路径是否有无法执行的尖角。
6. 检查目标货位是否被别的车占用。
7. 必要时从当前位置重新规划。

如果你想改“车应该去哪一个货位”，主要看这个模块。

### 7.5 `rule_engine.h/cpp`

文件：

```text
src/forklift_planner/include/forklift_planner/multi_vehicle/rule_engine.h
src/forklift_planner/src/multi_vehicle/rule_engine.cpp
```

作用：多车交通规则引擎。

它会处理：

```text
路径冲突预测
优先级判断
瓶颈资源占用
跟车距离
目标货位占用
等待和死锁
动作平滑
```

输出结果是每台车当前应该：

```text
停下
慢行
让行
正常走
加速通过
```

这个文件比较长，因为多车协调是整个项目最复杂的部分。

### 7.6 `traffic_resource.h` 和 `traffic_resource_map.h/cpp`

文件：

```text
src/forklift_planner/include/forklift_planner/multi_vehicle/traffic_resource.h
src/forklift_planner/include/forklift_planner/multi_vehicle/traffic_resource_map.h
src/forklift_planner/src/multi_vehicle/traffic_resource_map.cpp
```

作用：把地图里的关键通道抽象成“交通资源”。

例如：

```text
窄通道
瓶颈口
只能单车通过的位置
容易冲突的汇入口
```

如果两台车同时需要同一个资源，就要决定谁先走、谁等待。

### 7.7 `marker_publisher.h/cpp`

文件：

```text
src/forklift_planner/include/forklift_planner/multi_vehicle/marker_publisher.h
src/forklift_planner/src/multi_vehicle/marker_publisher.cpp
```

作用：发布 RViz 可视化。

它会显示：

```text
每台车的车身
每台车的路径
每台车的编号
车辆当前动作
冲突区域
坐标轴参考
```

发布 topic：

```text
/forklift_planner/markers
```

### 7.8 `multi_vehicle_config.h/cpp`

文件：

```text
src/forklift_planner/include/forklift_planner/multi_vehicle/multi_vehicle_config.h
src/forklift_planner/src/multi_vehicle/multi_vehicle_config.cpp
```

作用：读取 `planner_param.yaml` 里 `multi_vehicle` 下面的参数。

如果你给多车系统新增参数，一般要在这里增加读取逻辑。

## 8. `experiment/sandbox_msgs` 自定义消息包

路径：

```text
src/experiment/sandbox_msgs
```

作用：定义项目内部自定义 ROS 消息。

### 8.1 消息文件

```text
msg/
  AprilObject.msg
  Trajectory.msg
  TrajectoryPoint.msg
  ChassisCommand.msg
```

### 8.2 `AprilObject.msg`

内容：

```text
std_msgs/Header header

int32 VEHICLE=0
int32 CALIBRE=1
int32 OBSTACLE=2
int32 GOAL=3

int32 type
int32 id
float64 x
float64 y
float64 yaw

geometry_msgs/Polygon polygon
```

用途：表示动捕或定位系统识别到的对象。

常见字段：

```text
type
  对象类型。VEHICLE 表示车辆。

id
  车辆编号。

x / y
  平面位置。

yaw
  朝向角。

polygon
  物体轮廓。
```

### 8.3 `TrajectoryPoint.msg`

内容：

```text
float64 time
float64 x
float64 y
float64 yaw
float64 velocity
float64 acceleration
```

用途：一条轨迹中的一个点。

字段解释：

```text
time
  从轨迹开始到这个点的时间。

x / y / yaw
  这个时间点车辆应该到达的位置和朝向。

velocity
  速度。项目里也会用正负号表示前进/倒车方向。

acceleration
  加速度。
```

### 8.4 `Trajectory.msg`

内容：

```text
std_msgs/Header header
int32 target
TrajectoryPoint[] points
```

用途：一台车的一整条轨迹。

字段解释：

```text
target
  目标车辆编号。

points
  轨迹点数组。
```

例如 `/traj_0` 就是发给第 0 台车控制器的轨迹。

### 8.5 `ChassisCommand.msg`

内容：

```text
int32 target
float64 throttle
float64 steering
```

用途：控制器发给底盘的命令。

字段解释：

```text
target
  要控制哪台车。

throttle
  油门/速度控制量。

steering
  转向控制量。
```

## 9. `experiment/pure_pursuit` 纯跟踪控制器

路径：

```text
src/experiment/pure_pursuit
```

作用：根据轨迹和车辆当前位置，计算底盘控制命令。

主文件：

```text
src/experiment/pure_pursuit/src/pure_pursuit.cpp
```

订阅：

```text
/traj_i
/coord_speed_i
/object
```

发布：

```text
/chassis
/reached
/pure_pursuit
```

其中：

```text
/traj_i
  第 i 台车的轨迹。

/coord_speed_i
  多车协调器给第 i 台车的速度建议。

/object
  动捕定位，告诉控制器车辆现在在哪里。

/chassis
  控制器输出到底盘的命令。

/reached
  到达目标的提示。

/pure_pursuit
  RViz 可视化信息。
```

配置文件：

```text
src/experiment/pure_pursuit/config/pure_pursuit.yaml
src/experiment/pure_pursuit/config/vehicle_controller_gains.yaml
```

如果车跟踪路径太松、转弯跟不上、纵向速度不稳，可能需要调这里。

## 10. `experiment/lqr_controller` LQR 控制器

路径：

```text
src/experiment/lqr_controller
```

作用：另一种轨迹跟踪控制器，使用 LQR 状态反馈。

主文件：

```text
src/experiment/lqr_controller/src/lqr_controller_node.cpp
src/experiment/lqr_controller/src/lqr_controller.cpp
```

订阅：

```text
/object
/traj_i
/coord_speed_i
```

发布：

```text
/chassis
/lqr_debug
```

选择 LQR 的方式：

```bash
roslaunch forklift_planner realbridge_exp.launch controller:=lqr
```

默认是纯跟踪：

```bash
roslaunch forklift_planner realbridge_exp.launch controller:=pp
```

## 11. `experiment/chassis` 底盘包

路径：

```text
src/experiment/chassis
```

作用：把 ROS 控制命令发给真实底盘。

主文件：

```text
src/experiment/chassis/src/chassis_node.cpp
```

订阅：

```text
/chassis
```

发布：

```text
/velocity
```

它会把 `ChassisCommand` 转换成底盘串口协议。实车运行时这个节点很关键，因为最后真正动起来的是它。

配置文件：

```text
src/experiment/chassis/config/vehicle_chassis_gains.yaml
```

脚本：

```text
src/experiment/chassis/scripts/keyop.py
```

`keyop.py` 是键盘控制脚本，可用于手动测试底盘。

## 12. `experiment/nokov_localization` 动捕定位包

路径：

```text
src/experiment/nokov_localization
```

作用：把 Nokov/VRPN 动捕数据转换成项目使用的 `/object` 消息。

重要文件：

```text
script/nokov_localization.py
script/nokov_localization_v2.py
script/footprint_visualizer.py
script/bag_visualizer.py
script/vehicle_param.py
script/visualization.py
```

实车 launch 中使用的是：

```text
nokov_localization_v2.py
```

发布：

```text
/object
/nokov_info
/obstacles
```

解释：

```text
/object
  车辆位置和朝向。

/nokov_info
  动捕状态信息。

/obstacles
  障碍物轮廓。
```

## 13. `experiment/vrpn_client_ros` 动捕客户端包

路径：

```text
src/experiment/vrpn_client_ros
```

作用：连接 VRPN 服务器，接收动捕系统数据。

启动文件：

```text
src/experiment/vrpn_client_ros/launch/sample.launch
```

实车启动时会传入服务器 IP：

```bash
roslaunch forklift_planner realbridge_exp.launch server:=10.1.1.198
```

这里的 `10.1.1.198` 就是动捕服务器 IP。

## 14. launch 文件说明

### 14.1 `simulation.launch`

文件：

```text
src/forklift_planner/launch/simulation.launch
```

作用：单车规划仿真。

启动内容：

```text
map_node
planner_node
rviz
```

运行：

```bash
roslaunch forklift_planner simulation.launch
```

适合：

```text
看地图
测试单车路径
在 RViz 中点目标
```

### 14.2 `map.launch`

文件：

```text
src/forklift_map/launch/map.launch
```

作用和 `simulation.launch` 类似，也会加载地图和规划参数，并启动地图、规划和 RViz。

运行：

```bash
roslaunch forklift_map map.launch
```

### 14.3 `two_vehicle_sim.launch`

文件：

```text
src/forklift_planner/launch/two_vehicle_sim.launch
```

作用：双车仿真。

运行：

```bash
roslaunch forklift_planner two_vehicle_sim.launch
```

默认：

```text
A 车：0 -> 67
B 车：67 -> 0
```

适合：

```text
测试两车迎面冲突
观察错峰、等待、避让
```

### 14.4 `multi_vehicle_patrol.launch`

文件：

```text
src/forklift_planner/launch/multi_vehicle_patrol.launch
```

作用：多车仿真主入口。

启动内容：

```text
forklift_map/map_node
forklift_planner/multi_vehicle_patrol_node
rviz
```

运行：

```bash
roslaunch forklift_planner multi_vehicle_patrol.launch
```

默认按 `planner_param.yaml` 里的配置运行 8 台车。

### 14.5 `multi_vehicle_batch.launch`

文件：

```text
src/forklift_planner/launch/multi_vehicle_batch.launch
```

作用：无界面快速回归测试。

运行：

```bash
roslaunch forklift_planner multi_vehicle_batch.launch minutes:=120
```

解释：

```text
不启动 RViz
不按真实时间慢慢跑
快速模拟 120 分钟
如果发生碰撞，节点退出码为 1
```

适合开发者验证多车规则有没有明显问题。

### 14.6 `realbridge_exp.launch`

文件：

```text
src/forklift_planner/launch/realbridge_exp.launch
```

作用：实车实验总入口。

运行示例：

```bash
roslaunch forklift_planner realbridge_exp.launch server:=10.1.1.198 veh_count:=8 controller:=pp
```

启动内容：

```text
VRPN 动捕客户端
nokov_localization_v2.py
chassis_node
map_node
rviz
multi_vehicle_patrol_node，real_mode=true
多个 pure_pursuit 或 LQR 控制器
```

重要参数：

```text
server
  动捕服务器 IP。

veh_count
  运行几台车。

controller
  控制器类型，pp 或 lqr。

pose_timeout
  动捕多久没更新就认为失联。

arrive_tol
  到达目标的距离容差。

emerg_margin
  实车硬安全距离。

a_lat
  曲率限速侧向加速度上限。
```

### 14.7 `one_controller.launch`

文件：

```text
src/forklift_planner/launch/one_controller.launch
```

作用：启动某一台车的控制器。

它不是通常手动运行的入口，而是被 `realbridge_exp.launch` include 多次。

例如第 0 台车：

```text
target = 0
```

它会订阅：

```text
/traj_0
/coord_speed_0
```

并发布：

```text
/chassis
```

## 15. 常用命令

下面命令默认你已经进入真正的 ROS 工作区：

```bash
cd d:/desktop/叉车/demo/forklift_ws/forklift_ws
```

在 Linux/Ubuntu 里路径形式通常类似：

```bash
cd ~/forklift_ws
```

### 15.1 编译

```bash
catkin_make
```

或者如果使用 catkin tools：

```bash
catkin build
```

### 15.2 加载环境

每次新开终端后都要 source：

```bash
source devel/setup.bash
```

如果是 zsh：

```bash
source devel/setup.zsh
```

### 15.3 启动单车仿真

```bash
roslaunch forklift_planner simulation.launch
```

### 15.4 启动双车仿真

```bash
roslaunch forklift_planner two_vehicle_sim.launch
```

### 15.5 启动多车仿真

```bash
roslaunch forklift_planner multi_vehicle_patrol.launch
```

### 15.6 启动实车实验

```bash
roslaunch forklift_planner realbridge_exp.launch server:=10.1.1.198 veh_count:=8 controller:=pp
```

### 15.7 查看 topic

```bash
rostopic list
```

### 15.8 查看某个 topic 内容

```bash
rostopic echo /object
```

```bash
rostopic echo /coord_speed_0
```

### 15.9 查看 topic 发布频率

```bash
rostopic hz /object
```

### 15.10 查看节点

```bash
rosnode list
```

### 15.11 查看参数

```bash
rosparam list
```

```bash
rosparam get /forklift_planner/multi_vehicle/vehicle_count
```

### 15.12 临时修改参数

例如修改实车到点容差：

```bash
rosparam set /forklift_planner/multi_vehicle/real_arrive_tol 0.06
```

注意：有些参数只在节点启动时读取，运行中改不一定生效。

## 16. 新手推荐阅读顺序

如果你想看懂代码，建议不要从最长的 `multi_vehicle_patrol_node.cpp` 开始，会很痛苦。

推荐顺序：

1. `forklift_map/config/map_param.yaml`
2. `forklift_planner/config/planner_param.yaml`
3. `forklift_map/include/forklift_map/map_types.h`
4. `forklift_map/include/forklift_map/forklift_map.h`
5. `forklift_map/src/map_node.cpp`
6. `forklift_planner/include/forklift_planner/path_generator.h`
7. `forklift_planner/src/planner_node.cpp`
8. `forklift_planner/include/forklift_planner/multi_vehicle/vehicle_agent.h`
9. `forklift_planner/src/multi_vehicle/path_track.cpp`
10. `forklift_planner/src/multi_vehicle/footprint.cpp`
11. `forklift_planner/src/multi_vehicle/task_allocator.cpp`
12. `forklift_planner/src/multi_vehicle/rule_engine.cpp`
13. `forklift_planner/src/multi_vehicle_patrol_node.cpp`

这样读会更顺，因为你先知道“地图是什么”，再知道“路径是什么”，最后才看“多车怎么协调”。

## 17. 如果你想修改功能，该改哪里

### 17.1 改地图尺寸、货架尺寸、车辆尺寸

优先改：

```text
src/forklift_map/config/map_param.yaml
```

如果只是尺寸变化，不一定需要改代码。

如果要改变货架生成逻辑，改：

```text
src/forklift_map/src/forklift_map.cpp
```

### 17.2 改 RViz 地图显示

改：

```text
src/forklift_map/src/map_node.cpp
```

比如颜色、线宽、marker 形状、标签显示等。

### 17.3 改单车路径生成

改：

```text
src/forklift_planner/src/path_generator.cpp
src/forklift_planner/src/path_generator_internal.cpp
src/forklift_planner/src/path_generator_route.cpp
```

接口定义在：

```text
src/forklift_planner/include/forklift_planner/path_generator.h
```

### 17.4 改默认车数、起点、终点

改：

```text
src/forklift_planner/config/planner_param.yaml
```

重点参数：

```yaml
vehicle_count
start_slots
target_slots
randomize_start
simple_forward_demo
```

### 17.5 改多车让行规则

改：

```text
src/forklift_planner/src/multi_vehicle/rule_engine.cpp
```

相关参数在：

```text
src/forklift_planner/config/planner_param.yaml
```

重点参数：

```yaml
emergency_time
warning_time
action_hold_time
enable_priority_tiebreak
enable_deadlock_recovery
```

### 17.6 改任务分配逻辑

改：

```text
src/forklift_planner/src/multi_vehicle/task_allocator.cpp
```

比如：

```text
下一台车应该去哪个货位
是否允许去某些货位
是否过滤带倒车路径
是否过滤碰货架路径
```

### 17.7 改控制器参数

纯跟踪控制器：

```text
src/experiment/pure_pursuit/config/pure_pursuit.yaml
src/experiment/pure_pursuit/config/vehicle_controller_gains.yaml
```

LQR 控制器：

```text
src/experiment/lqr_controller/src/lqr_controller.cpp
src/experiment/lqr_controller/src/lqr_controller_node.cpp
```

### 17.8 改底盘通信

改：

```text
src/experiment/chassis/src/chassis_node.cpp
```

如果底盘协议变了，通常要改这里。

### 17.9 改动捕定位解析

改：

```text
src/experiment/nokov_localization/script/nokov_localization_v2.py
```

如果车辆 ID、坐标系、动捕 topic 名变了，大概率改这里。

## 18. 常见 topic 对照表

| Topic | 类型 | 谁发布 | 谁订阅 | 作用 |
|---|---|---|---|---|
| `/forklift_map/markers` | `MarkerArray` | `map_node` | RViz | 显示地图 |
| `/forklift_planner/markers` | `MarkerArray` | `planner_node` 或 `multi_vehicle_patrol_node` | RViz | 显示路径、车辆、冲突 |
| `/move_base_simple/goal` | `PoseStamped` | RViz | `planner_node` | 单车目标点 |
| `/initialpose` | `PoseWithCovarianceStamped` | RViz | `planner_node` | 单车初始位姿 |
| `/object` | `AprilObject` | `nokov_localization` | 规划器、控制器 | 车辆真实位置 |
| `/traj_0` | `Trajectory` | `multi_vehicle_patrol_node` | 第 0 台车控制器 | 第 0 台车轨迹 |
| `/coord_speed_0` | `Float64` | `multi_vehicle_patrol_node` | 第 0 台车控制器 | 第 0 台车协调速度 |
| `/coord_state_0` | `String` | `multi_vehicle_patrol_node` | 调试查看 | 第 0 台车协调状态 |
| `/chassis` | `ChassisCommand` | 控制器 | `chassis_node` | 底盘命令 |
| `/velocity` | `Float64` | `chassis_node` | 调试查看 | 底盘速度反馈 |
| `/rb_start` | `Bool` | 键盘/启动节点 | `multi_vehicle_patrol_node` | 实车开始运行 |
| `/estop` | `Bool` | 键盘/急停节点 | `multi_vehicle_patrol_node` | 实车急停 |

## 19. 常见问题排查

### 19.1 RViz 没有地图

检查：

```bash
rostopic list
```

有没有：

```text
/forklift_map/markers
```

如果没有，说明 `map_node` 没起来。

再检查：

```bash
rosnode list
```

有没有：

```text
/forklift_map
```

或：

```text
/map_node
```

### 19.2 RViz 有地图但没有车

检查有没有：

```text
/forklift_planner/markers
```

如果没有，说明规划节点没起来，或者多车节点没有发布 marker。

### 19.3 多车不动

检查参数：

```bash
rosparam get /forklift_planner/multi_vehicle/vehicle_count
```

检查是否处于实车模式：

```bash
rosparam get /forklift_planner/multi_vehicle/real_mode
```

如果 `real_mode=true`，车辆可能在等 `/rb_start`，或者没有收到 `/object` 定位。

### 19.4 实车模式车辆不动

按顺序检查：

1. `/object` 是否有数据：

```bash
rostopic echo /object
```

2. `/traj_0` 是否有轨迹：

```bash
rostopic echo /traj_0
```

3. `/coord_speed_0` 是否非零：

```bash
rostopic echo /coord_speed_0
```

4. `/chassis` 是否有控制命令：

```bash
rostopic echo /chassis
```

如果 `/object` 没数据，先查动捕和 `nokov_localization`。

如果 `/traj_0` 没数据，查 `multi_vehicle_patrol_node`。

如果 `/chassis` 没数据，查控制器。

### 19.5 编译找不到自定义消息

如果报错找不到：

```text
sandbox_msgs/Trajectory.h
sandbox_msgs/AprilObject.h
sandbox_msgs/ChassisCommand.h
```

说明自定义消息没编译好。

尝试：

```bash
catkin_make
source devel/setup.bash
```

然后重新编译或重新启动终端。

### 19.6 launch 找不到包

如果报：

```text
Resource not found: forklift_planner
```

通常是没有 source：

```bash
source devel/setup.bash
```

或者你不在正确的工作区。

### 19.7 实车突然停车

可能原因：

```text
动捕失联
触发 /estop
实车硬护栏检测到距离太近
多车规则判断前方冲突
控制器没有收到轨迹
底盘节点没有收到命令
```

优先查看：

```bash
rostopic echo /estop
rostopic echo /object
rostopic echo /coord_speed_0
```

## 20. 推荐的学习路线

如果你是小白，可以按这个节奏来：

### 第一步：只看 RViz 地图

运行：

```bash
roslaunch forklift_map map.launch
```

目标：

```text
知道地图长什么样
知道货位在哪里
知道 RViz marker 是什么
```

### 第二步：跑单车

运行：

```bash
roslaunch forklift_planner simulation.launch
```

目标：

```text
看一台车如何从起点到目标
理解路径点、车身、朝向
```

### 第三步：跑双车

运行：

```bash
roslaunch forklift_planner two_vehicle_sim.launch
```

目标：

```text
观察两台车相遇时如何避免冲突
```

### 第四步：跑多车

运行：

```bash
roslaunch forklift_planner multi_vehicle_patrol.launch
```

目标：

```text
观察多台车如何等待、让行、继续行驶
```

### 第五步：读配置文件

重点看：

```text
forklift_map/config/map_param.yaml
forklift_planner/config/planner_param.yaml
```

目标：

```text
知道哪些行为不用改代码，只改参数就行
```

### 第六步：读代码

按本文第 16 节的顺序读。

## 21. 项目核心思想总结

这个系统的核心不是“让一台车走到目标”，而是“让多台车在狭窄仓储环境里按固定路径安全运行”。

它的核心难点有三个：

1. 叉车不是点，车身有长度和宽度，转弯也受限制。
2. 仓库通道很窄，多车会争抢瓶颈区域。
3. 实车有定位延迟、控制误差和安全风险，所以仿真逻辑和实车逻辑要尽量一致。

所以项目采用了这样的设计：

```text
地图参数统一
路径生成统一
仿真和实车共用 multi_vehicle_patrol_node
实车只把位置来源换成 /object
控制器只负责跟踪 /traj_i 和 /coord_speed_i
```

这也是为什么 `multi_vehicle_patrol_node` 很重要：它既是仿真的大脑，也是实车协调的大脑。

## 22. 最重要的文件清单

如果只能记住几个文件，记住这些：

```text
src/forklift_map/config/map_param.yaml
  地图和车辆尺寸参数。

src/forklift_planner/config/planner_param.yaml
  规划、多车、速度、安全参数。

src/forklift_map/src/map_node.cpp
  地图可视化。

src/forklift_map/src/forklift_map.cpp
  地图生成。

src/forklift_planner/include/forklift_planner/path_generator.h
  路径生成器接口。

src/forklift_planner/src/path_generator*.cpp
  路径生成实现。

src/forklift_planner/src/planner_node.cpp
  单车仿真入口。

src/forklift_planner/src/two_vehicle_sim_node.cpp
  双车仿真入口。

src/forklift_planner/src/multi_vehicle_patrol_node.cpp
  多车仿真和实车协调主入口。

src/forklift_planner/src/multi_vehicle/rule_engine.cpp
  多车交通规则。

src/forklift_planner/src/multi_vehicle/task_allocator.cpp
  多车任务分配。

src/experiment/pure_pursuit/src/pure_pursuit.cpp
  纯跟踪控制器。

src/experiment/chassis/src/chassis_node.cpp
  底盘通信。

src/experiment/nokov_localization/script/nokov_localization_v2.py
  动捕定位转换。
```

## 23. 一句话记忆版

```text
forklift_map 负责“世界长什么样”
forklift_planner 负责“车该怎么走、谁先走”
sandbox_msgs 负责“节点之间说什么话”
nokov_localization 负责“实车现在在哪”
pure_pursuit / lqr_controller 负责“怎么跟轨迹”
chassis 负责“把命令发给底盘”
```

