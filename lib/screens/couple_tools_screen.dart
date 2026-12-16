import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 情侣工具（二改新增）：纪念日、点菜、自动报备、App使用统计、
/// 紧急联系、屏幕共享入口。基于 Togetherly (GPL-3.0) 二次开发。
class CoupleToolsScreen extends StatefulWidget {
  const CoupleToolsScreen({super.key});
  @override
  State<CoupleToolsScreen> createState() => _State();
}

class _State extends State<CoupleToolsScreen> with WidgetsBindingObserver {
  static const _ch = MethodChannel('love_app/couple_tools');
  SharedPreferences? _p;
  DateTime? _since;
  String _dish = '点下面随机抽一道';
  final _dishes = ['麻辣烫','牛肉面','饺子','火锅','烧烤','盖浇饭','黄焖鸡','螺蛳粉','炸鸡','寿司','披萨','家常炒菜'];
  Map<String,int> _votes = {};
  bool _reportOn = false;
  List<String> _log = [];
  List<dynamic> _usage = [];
  String _usageHint = '点「读取」查看今日各 App 使用时长（需在系统设置里授予使用情况访问）';
  final _phone = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }
  @override
  void dispose() { WidgetsBinding.instance.removeObserver(this); _phone.dispose(); super.dispose(); }

  Future<void> _load() async {
    _p = await SharedPreferences.getInstance();
    final ms = _p!.getInt('ct_since');
    setState(() {
      _since = ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
      _reportOn = _p!.getBool('ct_report') ?? false;
      _log = _p!.getStringList('ct_log') ?? [];
      _phone.text = _p!.getString('ct_phone') ?? '';
    });
  }
  Future<void> _addLog(String s) async {
    if (!_reportOn) return;
    final t = DateTime.now();
    _log.insert(0, '${t.month}/${t.day} ${t.hour.toString().padLeft(2,'0')}:${t.minute.toString().padLeft(2,'0')}  $s');
    _log = _log.take(100).toList();
    await _p?.setStringList('ct_log', _log);
    if (mounted) setState(() {});
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _addLog('打开了应用');
    if (s == AppLifecycleState.paused) _addLog('离开了应用');
  }

  Future<void> _usageStats() async {
    try {
      final r = await _ch.invokeListMethod<dynamic>('usageStats');
      setState(() { _usage = r ?? []; _usageHint = _usage.isEmpty ? '没有数据：请先授予「使用情况访问」权限后重试' : '今日使用时长'; });
    } on PlatformException catch (e) {
      setState(() => _usageHint = '读取失败：${e.message}');
    } on MissingPluginException {
      setState(() => _usageHint = '此功能仅安卓可用');
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final days = _since == null ? null : now.difference(DateTime(_since!.year,_since!.month,_since!.day)).inDays + 1;
    DateTime? next;
    if (_since != null) {
      next = DateTime(now.year, _since!.month, _since!.day);
      if (!next.isAfter(now)) next = DateTime(now.year + 1, _since!.month, _since!.day);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('情侣工具')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        _card('纪念日', Icons.favorite, [
          Text(days == null ? '还没设置在一起的日子' : '我们在一起第 $days 天', style: Theme.of(context).textTheme.headlineSmall),
          if (next != null) Text('下一个周年纪念日还有 ${next.difference(now).inDays} 天'),
          FilledButton(onPressed: () async {
            final d = await showDatePicker(context: context, initialDate: _since ?? now, firstDate: DateTime(2000), lastDate: now);
            if (d != null) { await _p?.setInt('ct_since', d.millisecondsSinceEpoch); setState(() => _since = d); }
          }, child: const Text('设置在一起的日子')),
        ]),
        _card('今天吃什么', Icons.restaurant, [
          Text(_dish, style: Theme.of(context).textTheme.headlineSmall),
          FilledButton(onPressed: () => setState(() => _dish = _dishes[Random().nextInt(_dishes.length)]), child: const Text('随机抽一道')),
          Wrap(spacing: 8, children: [for (final d in _dishes.take(6)) ActionChip(label: Text('$d ${_votes[d] ?? 0}票'), onPressed: () => setState(() => _votes[d] = (_votes[d] ?? 0) + 1))]),
          const Text('双人投票：点菜名投票，票高者定今晚菜单'),
        ]),
        _card('自动报备', Icons.notifications_active, [
          SwitchListTile(title: const Text('开启自动报备'), subtitle: const Text('记录打开/离开应用等状态（本机记录，双方授权后同步）'), value: _reportOn,
            onChanged: (v) async { await _p?.setBool('ct_report', v); setState(() => _reportOn = v); if (v) _addLog('开启了自动报备'); }),
          for (final l in _log.take(10)) ListTile(dense: true, leading: const Icon(Icons.circle, size: 8), title: Text(l)),
          if (_log.isEmpty) const Text('暂无报备记录'),
        ]),
        _card('App 使用统计', Icons.bar_chart, [
          Text(_usageHint),
          Row(children: [
            FilledButton(onPressed: _usageStats, child: const Text('读取今日统计')),
            const SizedBox(width: 8),
            OutlinedButton(onPressed: () => _ch.invokeMethod('openUsageAccess'), child: const Text('去授权')),
          ]),
          for (final u in _usage.take(10)) ListTile(dense: true, title: Text('${u['name']}'), trailing: Text('${u['minutes']} 分钟')),
        ]),
        _card('紧急联系', Icons.sos, [
          TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: '对方手机号'),
            onChanged: (v) => _p?.setString('ct_phone', v)),
          FilledButton(onPressed: () {
            if (_phone.text.trim().isEmpty) return;
            showDialog(context: context, builder: (c) => AlertDialog(title: const Text('紧急联系'), content: Text('拨打 ${_phone.text}？'),
              actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('取消')),
                FilledButton(onPressed: () { Navigator.pop(c); _ch.invokeMethod('dial', {'number': _phone.text.trim()}); }, child: const Text('拨打'))]));
          }, child: const Text('一键拨打对方')),
        ]),
        _card('屏幕共享 / 一起看', Icons.screen_share, [
          const Text('一起看片在原有「一起看」房间里；投屏共享点下面打开系统投屏设置。'),
          FilledButton(onPressed: () => _ch.invokeMethod('openCast'), child: const Text('打开系统投屏')),
        ]),
        const Padding(padding: EdgeInsets.symmetric(vertical: 12),
          child: Text('本应用基于开源项目 Togetherly（作者 THET1ME-1）二次开发，遵循 GPL-3.0，保留原作者版权与开源许可。', style: TextStyle(fontSize: 12, color: Colors.grey))),
      ]),
    );
  }
  Widget _card(String t, IconData i, List<Widget> c) => Card(margin: const EdgeInsets.only(bottom: 16),
    child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [Icon(i), const SizedBox(width: 8), Text(t, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))]),
      const SizedBox(height: 12), ...c])));
}
