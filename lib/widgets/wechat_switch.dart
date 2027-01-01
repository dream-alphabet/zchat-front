import 'package:flutter/material.dart';

// 消息/设置开关：Material 3 Switch（品牌色由主题 switchTheme 控制），保持 48dp 命中与读屏名称
class WeChatSwitch extends StatelessWidget {
  // 开关状态
  final bool value;
  // 状态变化回调
  final ValueChanged<bool> onChanged;
  // 屏幕阅读器名称（同行已把整行设为可点时也传）
  final String? label;
  // 保存中：禁用点击，避免重复请求
  final bool busy;

  const WeChatSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      child: Switch(
        value: value,
        onChanged: busy ? null : onChanged,
      ),
    );
  }
}
