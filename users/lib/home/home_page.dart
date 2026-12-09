import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../appointments/appointments_page.dart';
import '../auth/auth_guard.dart';
import '../auth/auth_service.dart';
import '../auth/change_password_page.dart';
import '../auth/login_page.dart';
import '../auth/password_prompt.dart';
import '../auth/signup_page.dart';
import '../contact/contact_page.dart';
import '../core/app_theme.dart';
import '../l10n/app_localizations.dart';
import '../money/my_money_page.dart';
import '../news/all_news_page.dart';
import '../news/news_model.dart';
import '../news/news_service.dart';
import '../notifications/notifications_page.dart';
import '../papers/papers_page.dart';
import '../polls/polls_page.dart';
import '../profile/profile_page.dart';
import '../reports/my_reports_page.dart';
import '../reports/report_page.dart';
import '../widgets/app_header.dart';
import '../widgets/home_screen_tip.dart';
import 'news_slider.dart';
import '../core/branding.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late Future<List<News>> _newsFuture;
  int _refreshes = 0; // pull-to-refresh also reloads the account card
  late final StreamSubscription<AuthState> _authSub;

  /// Logged in but not (yet) a verified citizen: the citizen-only tiles are
  /// shown locked. The database refuses those services anyway; this only
  /// says it before the person opens them. False until known.
  bool _notVerified = false;
  int _verifyCheck = 0;

  Future<void> _checkVerified() async {
    final check = ++_verifyCheck;
    var notVerified = false;
    if (AuthService.isLoggedIn) {
      try {
        final id = await Supabase.instance.client.rpc('my_citizen_id');
        notVerified = id == null;
      } catch (_) {
        notVerified = false; // unknown: leave the tiles open
      }
    }
    if (mounted && check == _verifyCheck && notVerified != _notVerified) {
      setState(() => _notVerified = notVerified);
    }
  }

  @override
  void initState() {
    super.initState();
    _newsFuture = NewsService.latest(limit: 3);
    _checkVerified();
    // Rebuild the header when the user logs in / out.
    _authSub = AuthService.onAuthStateChange.listen((_) {
      if (mounted) setState(() {});
      _checkVerified();
    });
    // Already logged in from a previous session? Remind them if needed.
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkPassword());
  }

  @override
  void dispose() {
    _authSub.cancel();
    super.dispose();
  }

  Future<void> _checkPassword() async {
    if (!AuthService.isLoggedIn) return;
    if (await AuthService.mustChangePassword() && mounted) {
      await showChangePasswordPrompt(context);
    }
  }

  Future<void> _reload() async {
    final future = NewsService.latest(limit: 3);
    Branding.load(); // the admin may have changed the logo
    _checkVerified(); // the admin may have approved the account meanwhile
    setState(() {
      _newsFuture = future;
      _refreshes++;
    });
    try {
      await future;
    } catch (_) {
      // Error is shown by the FutureBuilder.
    }
  }

  void _openLogin() {
    Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const LoginPage()));
  }

  /// Opens a page that needs an account (asks guests to log in first).
  Future<void> _openProtected(Widget page) async {
    if (!await requireLogin(context) || !mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  void _openService(_Service s) {
    if (s.needsCitizen && _notVerified) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).tileLockedMessage),
          ),
        );
      return;
    }
    _open(s.page, s.needsLogin);
  }

  void _open(Widget page, bool needsLogin) {
    if (needsLogin) {
      _openProtected(page);
    } else {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    }
  }

  void _openChangePassword() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const ChangePasswordPage()));
  }

  Future<void> _logout() async {
    final t = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.logoutConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(t.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(t.logout),
          ),
        ],
      ),
    );
    if (ok == true) await AuthService.signOut();
  }

  Widget _accountAction(AppLocalizations t) {
    final onPrimary = Theme.of(context).colorScheme.onPrimary;

    if (!AuthService.isLoggedIn) {
      return IconButton(
        tooltip: t.login,
        color: onPrimary,
        icon: const Icon(Icons.login),
        onPressed: _openLogin,
      );
    }

    return PopupMenuButton<String>(
      tooltip: t.account,
      iconColor: onPrimary,
      icon: const Icon(Icons.account_circle),
      onSelected: (v) {
        if (v == 'profile') _openProtected(const ProfilePage());
        if (v == 'password') _openChangePassword();
        if (v == 'logout') _logout();
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'profile',
          child: ListTile(
            leading: const Icon(Icons.person_outline),
            title: Text(t.myProfile),
          ),
        ),
        PopupMenuItem(
          value: 'password',
          child: ListTile(
            leading: const Icon(Icons.lock_reset),
            title: Text(t.changePassword),
          ),
        ),
        PopupMenuItem(
          value: 'logout',
          child: ListTile(
            leading: const Icon(Icons.logout),
            title: Text(t.logout),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppHeader(
        actions: [
          if (AuthService.isLoggedIn)
            NotificationBell(color: Theme.of(context).colorScheme.onPrimary),
          _accountAction(t),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 700;
            final services = <_Service>[
              // everyone (guests too)
              _Service(
                Icons.report_problem_outlined,
                t.reportProblem,
                t.reportProblemSubtitle,
                const ReportPage(),
                AppColors.services[0],
                needsLogin: false,
              ),
              _Service(
                Icons.how_to_vote_outlined,
                t.polls,
                t.pollsSubtitle,
                const PollsPage(),
                AppColors.services[1],
                // voting needs an account: guests are asked to log in first
              ),
              _Service(
                Icons.support_agent,
                t.contactUs,
                t.contactSubtitle,
                const ContactPage(),
                AppColors.services[2],
                needsLogin: false,
              ),
              // logged-in people only (what they see inside depends on
              // whether the admin verified them)
              if (AuthService.isLoggedIn) ...[
                _Service(
                  Icons.assignment_outlined,
                  t.myReports,
                  t.myReportsSubtitle,
                  const MyReportsPage(),
                  AppColors.services[3],
                ),
                // verified citizens only (locked while the account waits)
                _Service(
                  Icons.account_balance_wallet_outlined,
                  t.myMoney,
                  t.myMoneySubtitle,
                  const MyMoneyPage(),
                  AppColors.services[4],
                  needsCitizen: true,
                ),
                _Service(
                  Icons.description_outlined,
                  t.papers,
                  t.papersSubtitle,
                  const PapersPage(),
                  AppColors.services[5],
                  needsCitizen: true,
                ),
                _Service(
                  Icons.event_available,
                  t.appointments,
                  t.appointmentsSubtitle,
                  const AppointmentsPage(),
                  AppColors.services[6],
                  needsCitizen: true,
                ),
                _Service(
                  Icons.person_outline,
                  t.myProfile,
                  t.myProfileSubtitle,
                  const ProfilePage(),
                  AppColors.services[7],
                ),
              ],
            ];

            return ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                // Teal band behind the greeting; the news slider overlaps it.
                Stack(
                  children: [
                    Container(
                      height: wide ? 210 : 170,
                      decoration: const BoxDecoration(
                        gradient: AppColors.heroGradient,
                        borderRadius: BorderRadius.vertical(
                          bottom: Radius.circular(32),
                        ),
                      ),
                    ),
                    ContentWidth(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  t.homeWelcome,
                                  style: theme.textTheme.headlineSmall
                                      ?.copyWith(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                      ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  t.homeTagline,
                                  style: theme.textTheme.bodyLarge?.copyWith(
                                    color: Colors.white.withValues(alpha: 0.8),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          _SectionTitle(
                            t.latestNews,
                            light: true,
                            action: TextButton(
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const AllNewsPage(),
                                ),
                              ),
                              child: Text(t.seeAll),
                            ),
                          ),
                          _news(t, wide),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                ContentWidth(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // iPhone web: "Add to Home Screen" (stays logged in)
                      const HomeScreenTip(),
                      // signed up himself, not yet accepted by the admin
                      if (AuthService.isLoggedIn)
                        AccountWaitingCard(
                          key: ValueKey(
                            '${AuthService.currentUser?.id}-$_refreshes',
                          ),
                        ),
                      _SectionTitle(t.servicesTitle),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: LayoutBuilder(
                          builder: (context, inner) {
                            final cols = inner.maxWidth >= 860
                                ? 4
                                : inner.maxWidth >= 560
                                ? 3
                                : 2;
                            const gap = 12.0;
                            final w =
                                (inner.maxWidth - gap * (cols - 1)) / cols;
                            return Wrap(
                              spacing: gap,
                              runSpacing: gap,
                              children: [
                                for (final s in services)
                                  SizedBox(
                                    width: w,
                                    child: _ServiceTile(
                                      service: s,
                                      locked:
                                          s.needsLogin &&
                                          !AuthService.isLoggedIn,
                                      waiting: s.needsCitizen && _notVerified,
                                      onTap: () => _openService(s),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _news(AppLocalizations t, bool wide) {
    final ratio = wide ? 21 / 9 : 16 / 10;
    return FutureBuilder<List<News>>(
      future: _newsFuture,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return _SliderBox(
            ratio: ratio,
            child: const CircularProgressIndicator(),
          );
        }
        if (snap.hasError) {
          return _SliderBox(
            ratio: ratio,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.wifi_off, size: 40),
                const SizedBox(height: 8),
                Text(t.newsLoadError),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh),
                  label: Text(t.retry),
                ),
              ],
            ),
          );
        }
        final items = snap.data ?? const [];
        if (items.isEmpty) {
          return _SliderBox(
            ratio: ratio,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.newspaper, size: 40),
                const SizedBox(height: 8),
                Text(t.noNews),
              ],
            ),
          );
        }
        return NewsSlider(items: items, aspectRatio: ratio);
      },
    );
  }
}

/// One home service: icon, title, subtitle, page and its colour.
class _Service {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget page;
  final Color color;
  final bool needsLogin;
  final bool needsCitizen; // only for verified citizens

  const _Service(
    this.icon,
    this.title,
    this.subtitle,
    this.page,
    this.color, {
    this.needsLogin = true,
    this.needsCitizen = false,
  });
}

/// A service tile: coloured icon badge, bold title, short description.
class _ServiceTile extends StatefulWidget {
  final _Service service;
  final VoidCallback onTap;
  final bool locked; // guest: a small lock says "log in first"
  final bool waiting; // not verified yet: grey, lock, "After approval"

  const _ServiceTile({
    required this.service,
    required this.onTap,
    this.locked = false,
    this.waiting = false,
  });

  @override
  State<_ServiceTile> createState() => _ServiceTileState();
}

class _ServiceTileState extends State<_ServiceTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = AppLocalizations.of(context);
    final waiting = widget.waiting;
    // grey while the account waits for approval
    final s = waiting
        ? _Service(
            widget.service.icon,
            widget.service.title,
            t.tileAfterApproval,
            widget.service.page,
            AppColors.textMuted,
          )
        : widget.service;

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        transform: Matrix4.translationValues(0, _hover ? -3 : 0, 0),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _hover ? s.color.withValues(alpha: 0.5) : AppColors.border,
          ),
          boxShadow: [
            BoxShadow(
              color: s.color.withValues(alpha: _hover ? 0.18 : 0.06),
              blurRadius: _hover ? 22 : 12,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: widget.onTap,
            child: SizedBox(
              height: 150,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: AlignmentDirectional.topStart,
                              end: AlignmentDirectional.bottomEnd,
                              colors: [
                                s.color,
                                Color.lerp(s.color, Colors.black, 0.25)!,
                              ],
                            ),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(s.icon, color: Colors.white, size: 24),
                        ),
                        const Spacer(),
                        if (widget.locked || waiting)
                          Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              color: AppColors.background,
                              shape: BoxShape.circle,
                              border: Border.all(color: AppColors.border),
                            ),
                            child: const Icon(
                              Icons.lock_outline,
                              size: 14,
                              color: AppColors.textMuted,
                            ),
                          ),
                      ],
                    ),
                    const Spacer(),
                    Text(
                      s.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: waiting ? AppColors.textMuted : null,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      s.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.textMuted,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bold title with a gold bar, like "Latest news".
class _SectionTitle extends StatelessWidget {
  final String text;
  final bool light; // white text, on the teal band
  final Widget? action;

  const _SectionTitle(this.text, {this.light = false, this.action});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 12, 12),
      child: Row(
        children: [
          Container(
            width: 5,
            height: 22,
            decoration: BoxDecoration(
              color: AppColors.accent,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            text,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
              color: light ? Colors.white : AppColors.text,
            ),
          ),
          const Spacer(),
          ?action,
        ],
      ),
    );
  }
}

/// Keeps loading / error / empty states the same height as the slider.
class _SliderBox extends StatelessWidget {
  final Widget child;
  final double ratio;

  const _SliderBox({required this.child, required this.ratio});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: AspectRatio(
        aspectRatio: ratio,
        child: Card(child: Center(child: child)),
      ),
    );
  }
}
