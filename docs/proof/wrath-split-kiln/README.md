# 愤怒第 2 关分区验收

同一房间内依次经过扇形前场、折角检修道和月牙形炉坑。清完前场才开炉门，越过门槛才触发后场。炉门在后场战斗结束后重开，整关只结算一次馈赠。各深度沿用原有兵力和精英配额。

池岸有实体缓坡，角色可以从池底走回低台。后场守卫跨层时沿导航找坡，落池后沿缓坡回岸。近战冲锋经过池边时会制动。池岸和湖床没有被烘焙为日常追击路线。

两张截图均来自 Godot 4.7.2 Forward+ 的正式关卡。

- [俯视布局](overview.jpg)
- [后场第一人称](rear-crescent.jpg)

可直接运行 `res://maps/realms/wrath_2.tscn` 试玩首轮的 3 + 3 布置。回归用例位于 `tests/realm_wave_encounter_test.tscn`、`tests/wrath_realm_test.tscn` 和 `tests/campaign_realms_test.tscn`，覆盖前后区触发、出生点到低台的导航，以及玩家和敌人从熔岩池走上岸。
