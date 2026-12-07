import 'package:flutter/material.dart';
import 'package:oxwald_design/oxwald_design.dart';
import 'package:oxwald_infra/oxwald_infra.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../features/settings/settings_widgets.dart';
import '../../l10n/l10n.dart';
import 'pass_account.dart';
import 'player_sync.dart';

class AccountGate extends StatelessWidget {
  const AccountGate({super.key, required this.account, required this.child});

  final PlayerAccount account;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: account,
    builder: (context, _) {
      if (account.restoring) return const Scaffold(body: Center(child: CircularProgressIndicator()));
      if (account.isAuthenticated) return child;
      return LoginPage(account: account);
    },
  );
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.account});

  final PlayerAccount account;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _login = TextEditingController();
  final _password = TextEditingController();
  final _totp = TextEditingController();

  @override
  void dispose() {
    _login.dispose();
    _password.dispose();
    _totp.dispose();
    super.dispose();
  }

  Future<void> _signInWithPassword() async {
    final password = _password.text;
    await widget.account.signInWithPassword(_login.text, password, totp: _totp.text);
    if (mounted && !widget.account.needsTotp) _password.clear();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final account = widget.account;
    final grant = account.grant;
    final error = account.error;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(l10n.appName, style: Theme.of(context).textTheme.headlineMedium),
                    const SizedBox(height: 8),
                    Text(l10n.accountRequired),
                    const SizedBox(height: 24),
                    if (grant != null) ...[
                      Center(
                        child: QrImageView(data: grant.url.toString(), size: 180, backgroundColor: Colors.white),
                      ),
                      const SizedBox(height: 12),
                      SelectableText(grant.userCode, textAlign: TextAlign.center),
                      TextButton(
                        onPressed: () async => launchUrl(grant.url, mode: LaunchMode.externalApplication),
                        child: Text(l10n.accountOpenApproval),
                      ),
                    ] else ...[
                      OxwaldSsoButton(label: l10n.accountSignIn, onPressed: account.busy ? null : account.signIn),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _login,
                        enabled: !account.busy,
                        decoration: InputDecoration(labelText: l10n.accountLogin),
                        autofillHints: const [AutofillHints.username],
                        keyboardType: TextInputType.emailAddress,
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _password,
                        enabled: !account.busy,
                        obscureText: true,
                        decoration: InputDecoration(labelText: l10n.accountPassword),
                        autofillHints: const [AutofillHints.password],
                        onSubmitted: (_) => _signInWithPassword(),
                      ),
                      if (account.needsTotp) ...[
                        const SizedBox(height: 8),
                        TextField(
                          controller: _totp,
                          enabled: !account.busy,
                          decoration: InputDecoration(labelText: l10n.accountTotp),
                          autofillHints: const [AutofillHints.oneTimeCode],
                          keyboardType: TextInputType.number,
                          onSubmitted: (_) => _signInWithPassword(),
                        ),
                      ],
                      const SizedBox(height: 8),
                      FilledButton.tonal(
                        onPressed: account.busy ? null : _signInWithPassword,
                        child: Text(l10n.accountSignInPassword),
                      ),
                      if (account.passkeySupported)
                        TextButton(
                          onPressed: account.busy ? null : () => account.signInWithPasskey(identifier: _login.text),
                          child: Text(l10n.accountSignInPasskey),
                        ),
                    ],
                    if (account.busy) ...[
                      const LinearProgressIndicator(),
                      TextButton(onPressed: account.cancelSignIn, child: Text(l10n.commonCancel)),
                    ],
                    if (error != null)
                      Text(
                        l10n.localeName.startsWith('ru') ? error : l10n.accountSignInFailed,
                        style: TextStyle(color: Theme.of(context).colorScheme.error),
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

class PlayerAccountPage extends StatelessWidget {
  const PlayerAccountPage({super.key, required this.account, this.sync});

  final PlayerAccount account;
  final PlayerSyncController? sync;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([account, sync]),
    builder: (context, _) {
      final l10n = context.l10n;
      final controller = sync;
      final state = controller?.state;
      final name = account.displayName;
      final key = controller?.recoveryKey;
      final syncMessage = switch (state) {
        PlayerSyncState.synced => l10n.accountSyncReady,
        PlayerSyncState.waitingForFiles => l10n.accountSyncWaitingForFiles,
        PlayerSyncState.keyRequired => l10n.accountSyncKeyRequired,
        PlayerSyncState.failed => l10n.accountSyncFailed,
        _ => null,
      };
      return Scaffold(
        appBar: AppBar(title: Text(l10n.accountTitle)),
        body: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            if (name != null && name.isNotEmpty) Text(name, style: Theme.of(context).textTheme.headlineSmall),
            if (account.email case final email?) Text(email),
            if (!account.isOnline) Text(l10n.accountOffline),
            if (controller != null) ...[
              const SizedBox(height: 24),
              Text(l10n.accountSyncTitle, style: Theme.of(context).textTheme.titleLarge),
              if (syncMessage != null) Text(syncMessage),
              if (state == PlayerSyncState.running) const LinearProgressIndicator(),
              if (state == PlayerSyncState.keyRequired)
                OutlinedButton(
                  onPressed: () async {
                    final recoveryKey = await showDialog<String>(
                      context: context,
                      builder: (_) => const _RecoveryKeyDialog(),
                    );
                    if (recoveryKey != null) await controller.synchronize(key: recoveryKey);
                  },
                  child: Text(l10n.accountSyncRestore),
                ),
              if (key != null)
                TextButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => AlertDialog(
                      title: Text(l10n.accountSyncRecoveryKey),
                      content: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [Text(l10n.accountSyncKeyHint), const SizedBox(height: 12), SelectableText(key)],
                      ),
                      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.commonClose))],
                    ),
                  ),
                  child: Text(l10n.accountSyncRecoveryKey),
                ),
              OutlinedButton(
                onPressed: account.isOnline && state != PlayerSyncState.running
                    ? () => controller.synchronize(force: true)
                    : null,
                child: Text(l10n.accountSyncNow),
              ),
            ],
            const SizedBox(height: 24),
            SettingSwitch(
              setting: AppSettings.shareActivityCard,
              title: l10n.accountActivityCard,
              caption: l10n.accountActivityCardHint,
            ),
            const SizedBox(height: 24),
            FilledButton.tonal(onPressed: account.signOut, child: Text(l10n.accountSignOut)),
          ],
        ),
      );
    },
  );
}

class _RecoveryKeyDialog extends StatefulWidget {
  const _RecoveryKeyDialog();

  @override
  State<_RecoveryKeyDialog> createState() => _RecoveryKeyDialogState();
}

class _RecoveryKeyDialogState extends State<_RecoveryKeyDialog> {
  final _key = TextEditingController();

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.accountSyncRecoveryKey),
      content: TextField(
        autofocus: true,
        controller: _key,
        decoration: InputDecoration(labelText: l10n.accountSyncRecoveryKey),
        enableSuggestions: false,
        autocorrect: false,
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.commonCancel)),
        FilledButton(onPressed: () => Navigator.pop(context, _key.text), child: Text(l10n.accountSyncRestore)),
      ],
    );
  }
}
