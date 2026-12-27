import 'package:material_ui/material_ui.dart';

import '../models/task.dart';
import '../services/account_service.dart';
import '../services/ledger_builder.dart';
import '../theme/app_themes.dart';
import '../widgets/top_toast.dart';

class AccountPage extends StatefulWidget {
  const AccountPage({super.key, required this.accountService});

  final AccountService accountService;

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  late final TextEditingController _serverController;
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  List<RemoteLedgerTask> _tasks = const <RemoteLedgerTask>[];
  bool _busy = false;
  String? _error;

  AccountService get account => widget.accountService;

  @override
  void initState() {
    super.initState();
    _serverController = TextEditingController(text: account.baseUrl);
    account.addListener(_accountChanged);
    if (account.isLoggedIn) {
      _loadTasks();
    }
  }

  @override
  void dispose() {
    account.removeListener(_accountChanged);
    _serverController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _accountChanged() {
    if (mounted) {
      _serverController.text = account.baseUrl;
    }
  }

  Future<void> _login() async {
    if (_busy) {
      return;
    }
    final String username = _usernameController.text.trim();
    final String password = _passwordController.text;
    if (_serverController.text.trim().isEmpty) {
      setState(() => _error = '请填写同步服务器地址');
      return;
    }
    if (username.isEmpty || password.isEmpty) {
      setState(() => _error = '请输入账号和密码');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await account.setBaseUrl(_serverController.text);
      await account.login(username, password);
      _passwordController.clear();
      await _loadTasks();
      if (mounted) {
        TopToast.show(context, '登录成功');
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() => _error = error.toString().replaceFirst('Bad state: ', ''));
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _loadTasks() async {
    if (!account.isLoggedIn) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final List<RemoteLedgerTask> items = await account.listAllVisibleTasks();
      items.sort((RemoteLedgerTask a, RemoteLedgerTask b) {
        final int date = _dateOnly(b.task.businessDate).compareTo(_dateOnly(a.task.businessDate));
        if (date != 0) {
          return date;
        }
        return b.task.updatedAt.compareTo(a.task.updatedAt);
      });
      if (mounted) {
        setState(() => _tasks = items);
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() => _error = error.toString().replaceFirst('Bad state: ', ''));
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _logout() async {
    await account.logout();
    if (mounted) {
      setState(() => _tasks = const <RemoteLedgerTask>[]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppThemeSpec spec = AppThemeScope.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('我的账号'),
        actions: <Widget>[
          if (account.isLoggedIn)
            TextButton(
              key: const Key('account-logout'),
              onPressed: _busy ? null : _logout,
              child: const Text('退出'),
            ),
        ],
      ),
      body: ThemeBackdrop(
        spec: spec,
        scene: ThemeScene.world,
        child: account.isLoggedIn ? _accountBody(spec) : _loginBody(spec),
      ),
    );
  }

  Widget _loginBody(AppThemeSpec spec) {
    return ListView(
      key: const Key('account-login-page'),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
      children: <Widget>[
        ThemePanel(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                '登录同步账号',
                style: TextStyle(
                  color: spec.text,
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '管理员登录后可查看全部用户的所有单子，并按最近日期优先自动分组。'
                '普通账号只能查看自己的单子。',
                style: TextStyle(color: spec.muted, height: 1.5),
              ),
              const SizedBox(height: 14),
              TextField(
                key: const Key('account-server-url'),
                controller: _serverController,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: '同步服务器地址',
                  hintText: 'https://电脑IP:8443',
                  helperText: '必须使用 https；本机可填 https://localhost:8443',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('account-username'),
                controller: _usernameController,
                autofillHints: const <String>[AutofillHints.username],
                decoration: const InputDecoration(labelText: '账号'),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('account-password'),
                controller: _passwordController,
                obscureText: true,
                autofillHints: const <String>[AutofillHints.password],
                onSubmitted: (_) => _login(),
                decoration: const InputDecoration(labelText: '密码'),
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  key: const Key('account-error'),
                  style: TextStyle(
                    color: spec.danger,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              FilledButton.icon(
                key: const Key('account-login-button'),
                onPressed: _busy ? null : _login,
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.login),
                label: Text(_busy ? '正在登录…' : '登录'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _accountBody(AppThemeSpec spec) {
    final AccountUser user = account.session!.user;
    final Map<DateTime, List<RemoteLedgerTask>> groups = <DateTime, List<RemoteLedgerTask>>{};
    for (final RemoteLedgerTask item in _tasks) {
      groups.putIfAbsent(_dateOnly(item.task.businessDate), () => <RemoteLedgerTask>[]).add(item);
    }
    final List<DateTime> dates = groups.keys.toList()
      ..sort((DateTime a, DateTime b) => b.compareTo(a));
    return RefreshIndicator(
      onRefresh: _loadTasks,
      child: CustomScrollView(
        key: const Key('account-task-list'),
        slivers: <Widget>[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
              child: ThemePanel(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            user.displayName.isEmpty ? user.username : user.displayName,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          Text(
                            '${user.username} · ${user.isAdmin ? '管理员（可见全部账号）' : '普通账号'}'
                            ' · 共 ${_tasks.length} 单',
                            style: TextStyle(color: spec.muted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: const Key('account-refresh'),
                      tooltip: '刷新全部单',
                      onPressed: _busy ? null : _loadTasks,
                      icon: _busy
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_error != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: Text(
                  _error!,
                  style: TextStyle(color: spec.danger, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          if (_tasks.isEmpty && !_busy)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: Text('服务器里还没有任务')),
            ),
          for (final DateTime date in dates)
            SliverMainAxisGroup(
              slivers: <Widget>[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                    child: Row(
                      children: <Widget>[
                        Text(
                          '${date.year}年${date.month}月${date.day}日',
                          style: TextStyle(
                            color: spec.text,
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${groups[date]!.length} 单',
                          style: TextStyle(color: spec.muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverList.builder(
                  itemCount: groups[date]!.length,
                  itemBuilder: (BuildContext context, int index) {
                    return _remoteTaskCard(groups[date]![index], spec);
                  },
                ),
              ],
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }

  Widget _remoteTaskCard(RemoteLedgerTask item, AppThemeSpec spec) {
    final Task task = item.task;
    final TaskFields fields = task.fields;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: ThemePanel(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    '${task.displayGate} · ${task.displayFlight}',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                Text(
                  task.notifyTime == null ? '--' : formatHHmm(task.notifyTime!),
                  style: TextStyle(
                    color: spec.primary,
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '提交人：${item.ownerName.isEmpty ? '账号 ${item.ownerId ?? '-'}' : item.ownerName} · ${task.statusLabel}',
              style: TextStyle(color: spec.muted, fontSize: 12),
            ),
            const SizedBox(height: 5),
            Text(
              '${fields.airline} · ${fields.flightDate} · 机号 ${fields.aircraftNo}\n'
              '件数 ${fields.baggageCount ?? '待确认'} · 人数 ${fields.staffCount ?? '--'} · '
              '检查人 ${fields.securityStaff.join('、')}',
              style: const TextStyle(fontSize: 13, height: 1.45),
            ),
          ],
        ),
      ),
    );
  }

  DateTime _dateOnly(DateTime value) => DateTime(value.year, value.month, value.day);
}
