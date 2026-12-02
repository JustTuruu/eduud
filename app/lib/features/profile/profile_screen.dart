import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_client.dart';
import '../../core/models.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/app_nav_bar.dart';
import '../../shared/avatars.dart';
import '../../shared/form_widgets.dart';
import '../../shared/invoice_sheet.dart' show showGlassSheet;
import '../../shared/top_toast.dart';
import '../../shared/validators.dart';
import '../../shared/responsive.dart';
import '../../shared/tab_header.dart';
import '../../shared/widgets.dart';
import '../auth/auth_controller.dart';
import '../orders/orders_screen.dart' show ordersProvider;
import '../wallet/sub_page.dart';

/// Профайл ачаалж байх үеийн skeleton: avatar, хэтэвчийн карт, жагсаалтын мөрүүд.
class _ProfileSkeleton extends StatelessWidget {
  const _ProfileSkeleton();

  @override
  Widget build(BuildContext context) {
    final wide = Breakpoints.isWide(context);
    final bottom = NavMetrics.bottomInset(context) + 24;
    final person = const Row(children: [
      Skeleton(height: 64, width: 64, radius: 32),
      SizedBox(width: 16),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Skeleton(height: 20, width: 160),
            SizedBox(height: 8),
            Skeleton(height: 14, width: 100),
          ],
        ),
      ),
    ]);
    const wallet = Skeleton(height: 132, radius: AppRadius.card);
    final rows = Column(children: [
      for (var i = 0; i < 5; i++) ...[
        const Skeleton(height: 52, radius: 14),
        const SizedBox(height: 10),
      ],
    ]);
    final Widget body = wide
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 360,
                child: Column(children: [
                  person,
                  const SizedBox(height: 20),
                  wallet,
                ]),
              ),
              const SizedBox(width: 32),
              Expanded(child: rows),
            ],
          )
        : Column(children: [
            person,
            const SizedBox(height: 20),
            wallet,
            const SizedBox(height: 28),
            rows,
          ]);
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        bottom: false,
        child: PageFrame(
          maxWidth: wide ? 1040 : 720,
          child: Column(children: [
            const TabHeader(title: 'Профайл', showBalance: false),
            Expanded(
              child: SingleChildScrollView(
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(20, 8, 20, bottom),
                child: body,
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Профайл — хүн, түүний эрх ба хожсон бараа, дараа нь тохиргооны жагсаалтууд.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).valueOrNull;
    if (user == null) return const _ProfileSkeleton();
    final due = ref
            .watch(ordersProvider)
            .valueOrNull
            ?.where((o) => o.status == 'pending')
            .length ??
        0;

    final wide = Breakpoints.isWide(context);
    final header =
        _Header(user: user, onEdit: () => _editMenu(context, ref, user));
    final wallet = _WalletCard(user: user);
    final groups = _Groups(
      user: user,
      due: due,
      onPassword: () => _changePassword(context, ref),
      onLogout: () => _logout(context, ref),
    );
    final bottom = NavMetrics.bottomInset(context) + 24;

    Widget body;
    if (wide) {
      // Өргөн дэлгэц: зүүн багана — хүн + хэтэвч, баруун — жагсаалтууд.
      body = SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 8, 20, bottom),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 360,
              child: Column(children: [
                Reveal(index: 0, child: header),
                const SizedBox(height: 20),
                Reveal(index: 1, child: wallet),
              ]),
            ),
            const SizedBox(width: 32),
            Expanded(child: Reveal(index: 2, child: groups)),
          ],
        ),
      );
    } else {
      body = ListView(
        padding: EdgeInsets.fromLTRB(20, 8, 20, bottom),
        children: [
          Reveal(index: 0, child: header),
          const SizedBox(height: 20),
          Reveal(index: 1, child: wallet),
          const SizedBox(height: 28),
          Reveal(index: 2, child: groups),
        ],
      );
    }

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: AppBackground(
        seed: 'profile',
        child: SafeArea(
          bottom: false,
          child: PageFrame(
            maxWidth: wide ? 1040 : 720,
            child: Column(children: [
              const TabHeader(title: 'Профайл', showBalance: false),
              Expanded(child: body),
            ]),
          ),
        ),
      ),
    );
  }

  // ---------- Засах цэс ----------

  Future<void> _editMenu(
      BuildContext context, WidgetRef ref, UserProfile user) async {
    final choice = await showGlassSheet<String>(
      context,
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: GroupSection(dividerInset: 52, children: [
            GroupRow(
              leading: const _RowIcon(LucideIcons.userPen),
              title: 'Нэр солих',
              onTap: () => Navigator.pop(ctx, 'name'),
            ),
            GroupRow(
              leading: const _RowIcon(LucideIcons.palette),
              title: 'Аватар солих',
              onTap: () => Navigator.pop(ctx, 'avatar'),
            ),
          ]),
        ),
      ),
    );
    if (!context.mounted) return;
    if (choice == 'name') {
      await _editName(context, ref, user.name);
    } else if (choice == 'avatar') {
      await _editAvatar(context, ref, user);
    }
  }

  // ---------- Нэр ----------

  Future<void> _editName(
      BuildContext context, WidgetRef ref, String current) async {
    // Controller-ийг sheet өөрөө эзэмшинэ — эндээс дамжуулж өгөөд гаднаас
    // dispose хийвэл хаагдах animation дээр "used after dispose" алдаа гарна.
    final saved = await showGlassSheet<bool>(
      context,
      builder: (ctx) => _EditNameSheet(initialName: current, ref: ref),
    );

    if (saved == true && context.mounted) {
      showTopToast(context, 'Нэр солигдлоо', kind: TopToastKind.success);
    }
  }

  // ---------- Аватар ----------

  Future<void> _editAvatar(
      BuildContext context, WidgetRef ref, UserProfile user) async {
    final picked = await showGlassSheet<String>(
      context,
      builder: (ctx) => AvatarPicker(name: user.name, current: user.avatarUrl),
    );
    if (picked == null) return;

    try {
      await ref.read(dioProvider).patch('/me', data: {'avatarUrl': picked});
      await ref.read(authProvider.notifier).refreshProfile();
      if (context.mounted) {
        showTopToast(context, 'Аватар солигдлоо.', kind: TopToastKind.success);
      }
    } catch (e) {
      if (context.mounted) {
        showTopToast(context, apiErrorMessage(e), kind: TopToastKind.error);
      }
    }
  }

  // ---------- Нууц үг ----------

  Future<void> _changePassword(BuildContext context, WidgetRef ref) async {
    final changed = await showAppDialog<bool>(
      context,
      builder: (ctx) => _ChangePasswordDialog(ref: ref),
    );
    if (changed == true && context.mounted) {
      showTopToast(context, 'Нууц үг солигдлоо.', kind: TopToastKind.success);
    }
  }

  // ---------- Гарах ----------

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final confirmed = await showAppDialog<bool>(
      context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Гарах уу?',
                style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink)),
            const SizedBox(height: 22),
            PrimaryButton(
              alignment: Alignment.center,
              label: 'Гарах',
              icon: LucideIcons.logOut,
              gradient: AppColors.dangerGradient,
              foreground: AppColors.ctaInk,
              onPressed: () => Navigator.pop(ctx, true),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('Болих', style: TextStyle(color: AppColors.inkSoft)),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      await ref.read(authProvider.notifier).logout();
      if (context.mounted) context.go('/auth/login');
    }
  }
}

// ---------------------------------------------------------------------------

/// Мөрийн саарал (inkSoft) дүрс — өнгөт tile байхгүй.
class _RowIcon extends StatelessWidget {
  const _RowIcon(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) =>
      Icon(icon, size: 20, color: AppColors.inkSoft);
}

/// Толгой — карт биш: том аватар (borderHi цагираг), нэр, утас, засах товч.
class _Header extends StatelessWidget {
  const _Header({required this.user, required this.onEdit});

  final UserProfile user;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.borderHi),
          ),
          child:
              AppAvatar(name: user.name, avatarUrl: user.avatarUrl, size: 72),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(user.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      height: 1.15,
                      color: AppColors.ink)),
              const SizedBox(height: 4),
              Text(user.phone,
                  style: TextStyle(fontSize: 14, color: AppColors.muted)),
              if (user.isAdmin) ...[
                const SizedBox(height: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.fill,
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                    border: Border.all(color: AppColors.borderHi),
                  ),
                  child: Text('Админ',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.inkSoft)),
                ),
              ],
            ],
          ),
        ),
        AppIconButton(
          icon: LucideIcons.pencil,
          tooltip: 'Засах',
          onPressed: onEdit,
        ),
      ],
    );
  }
}

/// Хэтэвч — нэг гадаргуу: эрхийн үлдэгдэл, кредит, "Эрх авах".
class _WalletCard extends StatelessWidget {
  const _WalletCard({required this.user});

  final UserProfile user;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      child: AnimatedPressable(
        onPressed: () => context.push('/wallet'),
        scale: 0.99,
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text('${user.balance}',
                      style: TextStyle(
                        fontSize: 44,
                        fontWeight: FontWeight.w800,
                        height: 1.0,
                        letterSpacing: -0.8,
                        color: AppColors.ink,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      )),
                  const SizedBox(width: 8),
                  Text('эрх',
                      style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: AppColors.inkSoft)),
                ],
              ),
              if (user.bonusTokens > 0) ...[
                const SizedBox(height: 4),
                Text('${user.bonusTokens} урамшуулал',
                    style: TextStyle(fontSize: 13, color: AppColors.muted)),
              ],
              const SizedBox(height: 16),
              Container(height: 1, color: AppColors.border),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: Text('Кредит',
                      style: TextStyle(fontSize: 14, color: AppColors.inkSoft)),
                ),
                Text(formatMnt(user.creditMnt),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    )),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: Text('Оноо ${user.spentPoints}',
                      style: TextStyle(fontSize: 14, color: AppColors.inkSoft)),
                ),
                if (user.pointsHint.isNotEmpty)
                  Text(user.pointsHint,
                      style: TextStyle(fontSize: 12, color: AppColors.muted)),
              ]),
              const SizedBox(height: 16),
              PrimaryButton(
                label: 'Эрх авах',
                minHeight: 44,
                onPressed: () => context.push('/wallet'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Бүлэглэсэн жагсаалтууд.
class _Groups extends StatelessWidget {
  const _Groups({
    required this.user,
    required this.due,
    required this.onPassword,
    required this.onLogout,
  });

  final UserProfile user;
  final int due;
  final VoidCallback onPassword;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 28);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupSection(dividerInset: 52, children: [
          GroupRow(
            leading: const _RowIcon(LucideIcons.trophy),
            title: 'Хожсон бараа',
            trailing: due > 0 ? _Badge(count: due) : null,
            onTap: () => context.push('/orders'),
          ),
          GroupRow(
            leading: const _RowIcon(LucideIcons.packagePlus),
            title: 'Миний хүсэлтүүд',
            onTap: () => context.go('/requests'),
          ),
        ]),
        gap,
        GroupSection(title: 'Бүртгэл', dividerInset: 52, children: [
          GroupRow(
            leading: const _RowIcon(LucideIcons.keyRound),
            title: 'Нууц үг солих',
            onTap: onPassword,
          ),
        ]),
        gap,
        if (user.isAdmin) ...[
          GroupSection(title: 'Удирдлага', dividerInset: 52, children: [
            GroupRow(
              leading: const _RowIcon(LucideIcons.layoutDashboard),
              title: 'Админ хэсэг',
              onTap: () => context.push('/admin'),
            ),
          ]),
          gap,
        ],
        GroupSection(title: 'Тусламж', dividerInset: 52, children: [
          GroupRow(
            leading: const _RowIcon(LucideIcons.lifeBuoy),
            title: 'Тусламж',
            onTap: () => context.push('/help'),
          ),
          GroupRow(
            leading: const _RowIcon(LucideIcons.messageSquare),
            title: 'Санал хүсэлт',
            onTap: () => context.push('/feedback'),
          ),
        ]),
        gap,
        GroupSection(title: 'Нөхцөл', dividerInset: 52, children: [
          GroupRow(
            leading: const _RowIcon(LucideIcons.fileText),
            title: 'Үйлчилгээний нөхцөл',
            onTap: () => context.push('/content/terms'),
          ),
          GroupRow(
            leading: const _RowIcon(LucideIcons.shieldCheck),
            title: 'Нууцлалын бодлого',
            onTap: () => context.push('/content/privacy'),
          ),
        ]),
        gap,
        GroupSection(children: [
          Semantics(
            button: true,
            label: 'Гарах',
            child: AnimatedPressable(
              onPressed: onLogout,
              scale: 0.99,
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                alignment: Alignment.centerLeft,
                color: Colors.transparent,
                child: Row(children: [
                  Icon(LucideIcons.logOut, size: 20, color: AppColors.danger),
                  const SizedBox(width: 12),
                  Text('Гарах',
                      style: TextStyle(fontSize: 17, color: AppColors.danger)),
                ]),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 20),
        Center(
          child: Text('E-Duud 0.1.0',
              style: TextStyle(fontSize: 13, color: AppColors.muted)),
        ),
      ],
    );
  }
}

/// Төлөх хүлээж буй барааны тоо — улаан дугуй.
class _Badge extends StatelessWidget {
  const _Badge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
      padding: const EdgeInsets.symmetric(horizontal: 7),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.danger,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Text('$count',
          style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.ctaInk)),
    );
  }
}

class _EditNameSheet extends StatefulWidget {
  const _EditNameSheet({required this.initialName, required this.ref});

  final String initialName;
  final WidgetRef ref;

  @override
  State<_EditNameSheet> createState() => _EditNameSheetState();
}

class _EditNameSheetState extends State<_EditNameSheet> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialName);

  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _trimmed => _controller.text.trim();

  /// Хадгалах боломжтой эсэх: дүрэмд нийцсэн, өөрчлөгдсөн нэр.
  bool get _canSave =>
      !_loading &&
      Validators.name(_controller.text) == null &&
      _trimmed != widget.initialName.trim();

  Future<void> _save() async {
    if (!_canSave) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await widget.ref.read(dioProvider).patch('/me', data: {'name': _trimmed});
      await widget.ref.read(authProvider.notifier).refreshProfile();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = apiErrorMessage(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.of(context).viewInsets.bottom;
    final safeBottom = MediaQuery.of(context).viewPadding.bottom;
    final validation =
        _controller.text.isEmpty ? null : Validators.name(_controller.text);
    final error = _error ?? validation;
    return Padding(
      padding: EdgeInsets.only(bottom: inset),
      child: SingleChildScrollView(
        padding:
            EdgeInsets.fromLTRB(16, 8, 16, 20 + (inset > 0 ? 0 : safeBottom)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: AppIconButton(
                      icon: LucideIcons.chevronLeft,
                      tooltip: 'Болих',
                      onPressed: _loading ? null : () => Navigator.pop(context),
                    ),
                  ),
                ),
                Text('Нэр солих',
                    style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink)),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: AppIconButton(
                      icon: LucideIcons.check,
                      tooltip: 'Хадгалах',
                      color: AppColors.accent,
                      loading: _loading,
                      onPressed: _canSave ? _save : null,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: AppColors.fill,
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.only(left: 14, right: 4),
              child: TextField(
                controller: _controller,
                autofocus: true,
                enabled: !_loading,
                maxLength: Validators.nameMax,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() => _error = null),
                onSubmitted: (_) => _save(),
                style: TextStyle(fontSize: 17, color: AppColors.ink),
                cursorColor: AppColors.accent,
                buildCounter: (context,
                        {required currentLength,
                        required isFocused,
                        required maxLength}) =>
                    null,
                decoration: InputDecoration(
                  hintText: 'Шинэ нэр',
                  hintStyle: TextStyle(color: AppColors.muted),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  filled: false,
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  suffixIcon: _controller.text.isEmpty || _loading
                      ? null
                      : IconButton(
                          tooltip: 'Арилгах',
                          icon: Icon(LucideIcons.circleX,
                              size: 18, color: AppColors.muted),
                          onPressed: () => setState(_controller.clear),
                        ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      error ?? '',
                      style: TextStyle(
                          fontSize: 13,
                          height: 1.35,
                          color: error != null
                              ? AppColors.danger
                              : AppColors.muted),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text('${_controller.text.length}/${Validators.nameMax}',
                      style: TextStyle(fontSize: 13, color: AppColors.muted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChangePasswordDialog extends StatefulWidget {
  const _ChangePasswordDialog({required this.ref});

  final WidgetRef ref;

  @override
  State<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<_ChangePasswordDialog> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();

  bool _loading = false;
  int _shake = 0;
  String? _formError;
  String? _currentError;
  String? _nextError;
  String? _confirmError;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  /// ✓ идэвхтэй эсэх: гурван талбар бөглөгдсөн, хадгалж байгаа биш.
  bool get _canSave =>
      !_loading &&
      _current.text.isNotEmpty &&
      _next.text.isNotEmpty &&
      _confirm.text.isNotEmpty;

  Future<void> _save() async {
    if (!_canSave) return;
    final currentError =
        _current.text.isEmpty ? 'Одоогийн нууц үгээ бичнэ үү' : null;
    final nextError = Validators.password(_next.text);
    final confirmError = Validators.confirmPassword(_confirm.text, _next.text);

    setState(() {
      _currentError = currentError;
      _nextError = nextError;
      _confirmError = confirmError;
      _formError = null;
    });

    if (currentError != null || nextError != null || confirmError != null) {
      setState(() => _shake++);
      return;
    }

    setState(() => _loading = true);
    try {
      await widget.ref.read(dioProvider).post('/me/password', data: {
        'currentPassword': _current.text,
        'newPassword': _next.text,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _formError = apiErrorMessage(e);
          _shake++;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: AppIconButton(
                    icon: LucideIcons.chevronLeft,
                    tooltip: 'Болих',
                    onPressed: _loading ? null : () => Navigator.pop(context),
                  ),
                ),
              ),
              Text('Нууц үг солих',
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink)),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: AppIconButton(
                    icon: LucideIcons.check,
                    tooltip: 'Хадгалах',
                    color: AppColors.accent,
                    loading: _loading,
                    onPressed: _canSave ? _save : null,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ErrorBanner(message: _formError, shakeToken: _shake),
          PasswordField(
            label: 'Одоогийн нууц үг',
            controller: _current,
            hint: 'Одоогийн нууц үг',
            error: _currentError,
            enabled: !_loading,
            shakeToken: _shake,
            textInputAction: TextInputAction.next,
            onChanged: (_) => setState(() => _currentError = null),
          ),
          const SizedBox(height: 14),
          PasswordField(
            label: 'Шинэ нууц үг',
            controller: _next,
            hint: 'Хамгийн багадаа 8 тэмдэгт',
            error: _nextError,
            enabled: !_loading,
            shakeToken: _shake,
            textInputAction: TextInputAction.next,
            onChanged: (_) => setState(() {
              if (_nextError != null) {
                _nextError = Validators.password(_next.text);
              }
              if (_confirmError != null) {
                _confirmError =
                    Validators.confirmPassword(_confirm.text, _next.text);
              }
            }),
          ),
          PasswordStrengthMeter(password: _next.text),
          const SizedBox(height: 14),
          PasswordField(
            label: 'Шинэ нууц үгээ давтах',
            controller: _confirm,
            hint: 'Дахин бичнэ үү',
            error: _confirmError,
            enabled: !_loading,
            shakeToken: _shake,
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() {
              if (_confirmError != null) {
                _confirmError =
                    Validators.confirmPassword(_confirm.text, _next.text);
              }
            }),
            onSubmitted: (_) => _save(),
          ),
        ],
      ),
    );
  }
}
