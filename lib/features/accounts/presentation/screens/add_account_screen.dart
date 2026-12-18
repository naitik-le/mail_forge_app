import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mail_forge/core/constants/app_layout.dart';
import 'package:mail_forge/core/utils/app_snack_bar.dart';
import 'package:mail_forge/shared/widgets/widgets.dart';
import 'package:mail_forge/features/accounts/domain/entities/auth_method.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';
import 'package:mail_forge/features/accounts/presentation/providers/add_account_flow_provider.dart';

final _addAccountControllerProvider = Provider.autoDispose.family<TextEditingController, String>((ref, key) {
  final controller = TextEditingController();
  ref.onDispose(controller.dispose);
  return controller;
});

/// Polished account setup screen supporting provider discovery and manual
/// IMAP/SMTP configuration with live connection verification before saving.
class AddAccountScreen extends ConsumerWidget {
  const AddAccountScreen({super.key});

  void _syncController(TextEditingController controller, String value) {
    if (controller.text == value) return;
    controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final flow = ref.watch(addAccountFlowProvider);
    final notifier = ref.read(addAccountFlowProvider.notifier);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final emailController = ref.watch(_addAccountControllerProvider('email'));
    final displayNameController = ref.watch(_addAccountControllerProvider('displayName'));
    final usernameController = ref.watch(_addAccountControllerProvider('username'));
    final secretController = ref.watch(_addAccountControllerProvider('secret'));
    final imapHostController = ref.watch(_addAccountControllerProvider('imapHost'));
    final imapPortController = ref.watch(_addAccountControllerProvider('imapPort'));
    final smtpHostController = ref.watch(_addAccountControllerProvider('smtpHost'));
    final smtpPortController = ref.watch(_addAccountControllerProvider('smtpPort'));

    _syncController(emailController, flow.emailAddress);
    _syncController(displayNameController, flow.displayName);
    _syncController(usernameController, flow.username);
    _syncController(secretController, flow.secret);
    _syncController(imapHostController, flow.imapHost);
    _syncController(imapPortController, flow.imapPort);
    _syncController(smtpHostController, flow.smtpHost);
    _syncController(smtpPortController, flow.smtpPort);

    return AppScaffold(
      title: 'Add Email Account',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionHeader(title: 'Account Identity', subtitle: 'Supports Gmail, Outlook, Yahoo, Zoho, and custom IMAP/SMTP.'),
                const SizedBox(height: AppLayout.spacingSm),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Chip(label: Text(flow.providerInfo.displayName), visualDensity: VisualDensity.compact),
                ),
                const SizedBox(height: AppLayout.spacingLg),
                AppTextField(
                  label: 'Email Address',
                  hintText: 'you@example.com',
                  controller: emailController,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  prefixIcon: const Icon(Icons.alternate_email),
                  onChanged: notifier.updateEmail,
                ),
                const SizedBox(height: AppLayout.spacingMd),
                AppTextField(
                  label: 'Display Name',
                  hintText: 'Your name',
                  controller: displayNameController,
                  textInputAction: TextInputAction.next,
                  prefixIcon: const Icon(Icons.badge_outlined),
                  onChanged: notifier.updateDisplayName,
                ),
                const SizedBox(height: AppLayout.spacingMd),
                AppButton(
                  label: flow.isDiscovering ? 'Detecting Server Settings...' : 'Auto-Detect Server Settings',
                  icon: Icons.travel_explore,
                  variant: AppButtonVariant.secondary,
                  isLoading: flow.isDiscovering,
                  onPressed: notifier.discoverSettings,
                ),
                if (flow.discoveryNote != null) ...[
                  const SizedBox(height: AppLayout.spacingSm),
                  Text(flow.discoveryNote!, style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.primary)),
                ],
                if (flow.providerInfo.policyNote != null) ...[
                  const SizedBox(height: AppLayout.spacingSm),
                  Container(
                    padding: const EdgeInsets.all(AppLayout.spacingSm),
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(AppLayout.radiusSm),
                    ),
                    child: Text(flow.providerInfo.policyNote!, style: theme.textTheme.bodySmall),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppLayout.spacingMd),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionHeader(title: 'Authentication', subtitle: 'Select an authentication method supported by your provider.'),
                const SizedBox(height: AppLayout.spacingMd),
                SegmentedButton<EmailAuthMethod>(
                  showSelectedIcon: false,
                  segments: flow.supportedAuthMethods
                      .map(
                        (method) => ButtonSegment<EmailAuthMethod>(
                          value: method,
                          label: Text(_authLabel(method), maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(growable: false),
                  selected: {flow.authMethod},
                  style: ButtonStyle(iconSize: WidgetStatePropertyAll(16), textStyle: WidgetStatePropertyAll(TextStyle(fontSize: 12))),
                  onSelectionChanged: (selection) {
                    notifier.selectAuthMethod(selection.first);
                  },
                ),
                const SizedBox(height: AppLayout.spacingLg),
                AppTextField(
                  label: 'Username',
                  hintText: 'Full email address or account username',
                  controller: usernameController,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  prefixIcon: const Icon(Icons.person_outline),
                  onChanged: notifier.updateUsername,
                ),
                const SizedBox(height: AppLayout.spacingMd),
                AppTextField(
                  label: _secretLabel(flow.authMethod),
                  hintText: _secretHint(flow.authMethod),
                  controller: secretController,
                  obscureText: flow.obscureSecret,
                  textInputAction: TextInputAction.next,
                  prefixIcon: const Icon(Icons.lock_outline),
                  onChanged: notifier.updateSecret,
                  suffixIcon: IconButton(
                    onPressed: notifier.toggleSecretVisibility,
                    tooltip: flow.obscureSecret ? 'Show secret' : 'Hide secret',
                    icon: Icon(flow.obscureSecret ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppLayout.spacingMd),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionHeader(title: 'Incoming IMAP Server', subtitle: 'Configure encrypted IMAP receiving settings.'),
                const SizedBox(height: AppLayout.spacingLg),
                _ServerHostPortRow(
                  hostField: AppTextField(
                    label: 'IMAP Hostname',
                    hintText: 'imap.example.com',
                    controller: imapHostController,
                    keyboardType: TextInputType.url,
                    prefixIcon: const Icon(Icons.dns_outlined),
                    onChanged: notifier.updateImapHost,
                  ),
                  portField: AppTextField(
                    label: 'Port',
                    hintText: '993',
                    controller: imapPortController,
                    keyboardType: TextInputType.number,
                    prefixIcon: const Icon(Icons.settings_ethernet),
                    onChanged: notifier.updateImapPort,
                  ),
                ),
                const SizedBox(height: AppLayout.spacingMd),
                _TlsModeSelector(label: 'Incoming TLS Security', selected: flow.imapTls, onChanged: notifier.updateImapTls),
                const SizedBox(height: AppLayout.spacingSm),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Trust unverified TLS certificate'),
                  subtitle: const Text('Only enable for self-signed or newer CA servers.'),
                  value: flow.imapAllowUntrustedCert,
                  onChanged: notifier.setImapAllowUntrustedCert,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppLayout.spacingMd),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionHeader(title: 'Outgoing SMTP Server', subtitle: 'Configure encrypted SMTP sending settings.'),
                const SizedBox(height: AppLayout.spacingLg),
                _ServerHostPortRow(
                  hostField: AppTextField(
                    label: 'SMTP Hostname',
                    hintText: 'smtp.example.com',
                    controller: smtpHostController,
                    keyboardType: TextInputType.url,
                    prefixIcon: const Icon(Icons.outbox_outlined),
                    onChanged: notifier.updateSmtpHost,
                  ),
                  portField: AppTextField(
                    label: 'Port',
                    hintText: '465',
                    controller: smtpPortController,
                    keyboardType: TextInputType.number,
                    prefixIcon: const Icon(Icons.settings_ethernet),
                    onChanged: notifier.updateSmtpPort,
                  ),
                ),
                const SizedBox(height: AppLayout.spacingMd),
                _TlsModeSelector(label: 'Outgoing TLS Security', selected: flow.smtpTls, onChanged: notifier.updateSmtpTls),
                const SizedBox(height: AppLayout.spacingSm),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Trust unverified TLS certificate'),
                  subtitle: const Text('Only enable for self-signed or newer CA servers.'),
                  value: flow.smtpAllowUntrustedCert,
                  onChanged: notifier.setSmtpAllowUntrustedCert,
                ),
              ],
            ),
          ),
          if (flow.errorMessage != null) ...[
            const SizedBox(height: AppLayout.spacingMd),
            Text(flow.errorMessage!, style: theme.textTheme.bodyMedium?.copyWith(color: colorScheme.error)),
          ],
          const SizedBox(height: AppLayout.spacingLg),
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = AppLayout.isWideViewport(constraints.maxWidth);
              final cancelButton = AppButton(
                label: 'Cancel',
                variant: AppButtonVariant.secondary,
                expand: !isWide,
                onPressed: () => Navigator.of(context).maybePop(),
              );
              final saveButton = AppButton(
                label: flow.isVerifyingAndSaving ? 'Verifying Connection...' : 'Verify & Save Account',
                icon: Icons.check_circle_outline,
                isLoading: flow.isVerifyingAndSaving,
                expand: !isWide,
                onPressed: () async {
                  final saved = await notifier.testAndSaveAccount();
                  if (!context.mounted) return;
                  if (saved != null) {
                    AppSnackBar.showSuccess(context, message: 'Connected and saved ${saved.emailAddress}.');
                    Navigator.of(context).maybePop();
                  } else {
                    final err = ref.read(addAccountFlowProvider).errorMessage;
                    if (err != null) {
                      AppSnackBar.showError(context, message: err);
                    }
                  }
                },
              );

              if (isWide) {
                return Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    cancelButton,
                    const SizedBox(width: AppLayout.spacingMd),
                    saveButton,
                  ],
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  saveButton,
                  const SizedBox(height: AppLayout.spacingSm),
                  cancelButton,
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  String _authLabel(EmailAuthMethod method) {
    return switch (method) {
      EmailAuthMethod.password => 'Password',
      EmailAuthMethod.appPassword => 'App Password',
      EmailAuthMethod.oauth2 => 'OAuth 2.0',
    };
  }

  String _secretLabel(EmailAuthMethod method) {
    return switch (method) {
      EmailAuthMethod.password => 'Password',
      EmailAuthMethod.appPassword => 'App Password',
      EmailAuthMethod.oauth2 => 'OAuth 2.0 Access Token',
    };
  }

  String _secretHint(EmailAuthMethod method) {
    return switch (method) {
      EmailAuthMethod.password => 'Enter account password',
      EmailAuthMethod.appPassword => 'Enter provider-issued app password',
      EmailAuthMethod.oauth2 => 'Paste provider OAuth 2.0 access token',
    };
  }
}

class _ServerHostPortRow extends StatelessWidget {
  const _ServerHostPortRow({required this.hostField, required this.portField});

  final Widget hostField;
  final Widget portField;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (AppLayout.isWideViewport(constraints.maxWidth)) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: hostField),
              const SizedBox(width: AppLayout.spacingMd),
              Expanded(flex: 1, child: portField),
            ],
          );
        }
        return Column(
          children: [
            hostField,
            const SizedBox(height: AppLayout.spacingMd),
            portField,
          ],
        );
      },
    );
  }
}

class _TlsModeSelector extends StatelessWidget {
  const _TlsModeSelector({required this.label, required this.selected, required this.onChanged});

  final String label;
  final TlsSecurityMode selected;
  final ValueChanged<TlsSecurityMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: AppLayout.spacingSm),
        SegmentedButton<TlsSecurityMode>(
          segments: const [
            ButtonSegment<TlsSecurityMode>(value: TlsSecurityMode.sslTls, label: Text('SSL / TLS')),
            ButtonSegment<TlsSecurityMode>(value: TlsSecurityMode.startTls, label: Text('STARTTLS')),
          ],
          style: ButtonStyle(iconSize: WidgetStatePropertyAll(16), textStyle: WidgetStatePropertyAll(TextStyle(fontSize: 12))),
          selected: {selected == TlsSecurityMode.none ? TlsSecurityMode.sslTls : selected},
          onSelectionChanged: (selection) => onChanged(selection.first),
        ),
      ],
    );
  }
}
