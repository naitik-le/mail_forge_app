import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// UI-level incoming mail protocol choices shown in the account setup screen.
enum IncomingProtocolOption {
  imap(label: 'IMAP', defaultPort: '993'),
  pop3(label: 'POP3', defaultPort: '995');

  const IncomingProtocolOption({
    required this.label,
    required this.defaultPort,
  });

  final String label;
  final String defaultPort;
}

/// Immutable UI state for [AddAccountScreen], avoiding any `setState` usage.
@immutable
class AccountSetupUiState {
  const AccountSetupUiState({
    this.protocol = IncomingProtocolOption.imap,
    this.obscurePassword = true,
    this.useIncomingSsl = true,
    this.useOutgoingSsl = true,
  });

  final IncomingProtocolOption protocol;
  final bool obscurePassword;
  final bool useIncomingSsl;
  final bool useOutgoingSsl;

  AccountSetupUiState copyWith({
    IncomingProtocolOption? protocol,
    bool? obscurePassword,
    bool? useIncomingSsl,
    bool? useOutgoingSsl,
  }) {
    return AccountSetupUiState(
      protocol: protocol ?? this.protocol,
      obscurePassword: obscurePassword ?? this.obscurePassword,
      useIncomingSsl: useIncomingSsl ?? this.useIncomingSsl,
      useOutgoingSsl: useOutgoingSsl ?? this.useOutgoingSsl,
    );
  }
}

/// Riverpod notifier controlling UI state on the Add Account screen.
class AccountSetupUiNotifier extends Notifier<AccountSetupUiState> {
  @override
  AccountSetupUiState build() => const AccountSetupUiState();

  void selectProtocol(IncomingProtocolOption protocol) {
    state = state.copyWith(protocol: protocol);
  }

  void togglePasswordVisibility() {
    state = state.copyWith(obscurePassword: !state.obscurePassword);
  }

  void setIncomingSsl(bool enabled) {
    state = state.copyWith(useIncomingSsl: enabled);
  }

  void setOutgoingSsl(bool enabled) {
    state = state.copyWith(useOutgoingSsl: enabled);
  }
}

final accountSetupUiProvider =
    NotifierProvider.autoDispose<AccountSetupUiNotifier, AccountSetupUiState>(
      AccountSetupUiNotifier.new,
    );
