// ResQFlood | Shelter Manager | Auth: Waiting for approval
import 'package:flutter/material.dart';

class ManagerPendingApprovalScreen extends StatelessWidget {
  const ManagerPendingApprovalScreen({
    super.key,
    required this.onCheckStatus,
    required this.onSignOut,
    this.approvalStatus = 'pending',
    this.phone,
    this.organisation,
    this.rejectionReason,
    this.isChecking = false,
    this.onSos,
    this.onUseAsResident,
  });

  /// Opens the person's own rescue request form.
  final VoidCallback? onSos;

  /// Cancels the application and returns to a Resident account.
  final Future<void> Function()? onUseAsResident;

  final VoidCallback onCheckStatus;
  final Future<void> Function() onSignOut;
  final String approvalStatus;
  final String? phone;
  final String? organisation;
  final String? rejectionReason;
  final bool isChecking;

  bool get _isRejected => approvalStatus == 'rejected';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Shelter Manager Access'),
        actions: [
          IconButton(
            key: const Key('pending_sign_out_icon'),
            tooltip: 'Sign out',
            onPressed: onSignOut,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 16),
              Center(
                child: Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: _isRejected
                        ? colors.errorContainer
                        : colors.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _isRejected
                        ? Icons.block_outlined
                        : Icons.hourglass_top_rounded,
                    size: 40,
                    color: _isRejected
                        ? colors.onErrorContainer
                        : colors.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                _isRejected ? 'Account Not Approved' : 'Waiting for approval',
                key: const Key('pending_approval_title'),
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                _isRejected
                    ? 'Your shelter manager account request was rejected by an administrator. You cannot access shelter or victim records.'
                    : 'Your shelter manager account is awaiting administrator verification and zone assignment. You cannot access shelter or victim data until approved.',
                key: const Key('pending_approval_message'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              if ((phone != null && phone!.isNotEmpty) ||
                  (organisation != null && organisation!.isNotEmpty) ||
                  (_isRejected &&
                      rejectionReason != null &&
                      rejectionReason!.isNotEmpty)) ...[
                const SizedBox(height: 24),
                Card(
                  elevation: 0,
                  color: colors.surfaceContainerHighest.withValues(alpha: 0.5),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (phone != null && phone!.isNotEmpty) ...[
                          Text(
                            'Registered Mobile',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            phone!,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                        if (organisation != null &&
                            organisation!.isNotEmpty) ...[
                          if (phone != null && phone!.isNotEmpty)
                            const SizedBox(height: 12),
                          Text(
                            'Organisation',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            organisation!,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                        if (_isRejected &&
                            rejectionReason != null &&
                            rejectionReason!.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Text(
                            'Reason',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: colors.error,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            rejectionReason!,
                            key: const Key('rejection_reason_text'),
                            style: theme.textTheme.bodyMedium,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 32),
              FilledButton.icon(
                key: const Key('check_approval_status_button'),
                style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
                onPressed: isChecking ? null : onCheckStatus,
                icon: isChecking
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.refresh),
                label: Text(
                  isChecking ? 'Checking status...' : 'Check Approval Status',
                ),
              ),
              const SizedBox(height: 12),
              if (onSos != null) ...[
                FilledButton.icon(
                  key: const Key('pending_sos_button'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 52),
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: onSos,
                  icon: const Icon(Icons.sos),
                  label: const Text('I need rescue (SOS)'),
                ),
                const SizedBox(height: 4),
              ],
              if (onUseAsResident != null) ...[
                OutlinedButton.icon(
                  key: const Key('pending_use_resident_button'),
                  onPressed: onUseAsResident,
                  icon: const Icon(Icons.person_outline),
                  label: const Text('Use this number as Resident instead'),
                ),
                const SizedBox(height: 4),
              ],
              OutlinedButton.icon(
                key: const Key('pending_sign_out_button'),
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: onSignOut,
                icon: const Icon(Icons.logout),
                label: const Text('Sign Out'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
