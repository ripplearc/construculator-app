import 'package:construculator/features/preview/presentation/bloc/prepared_for_bloc/prepared_for_bloc.dart';
import 'package:construculator/libraries/extensions/build_context_extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The sheet that picks the project contact named under Prepared for.
// TODO: [CA-1646] Add the "Add contact" row and its form. https://ripplearc.youtrack.cloud/issue/CA-1646
// TODO: [CA-1698] Use the CoreUI text link button for Remove. https://ripplearc.youtrack.cloud/issue/CA-1698
// TODO: [CA-1699] Match the failure messages to the storyboard once it has them. https://ripplearc.youtrack.cloud/issue/CA-1699
class PreparedForSheet extends StatelessWidget {
  /// Key of the line shown when the project has no contacts.
  static const emptyKey = Key('prepared_for_empty');

  /// Key of the row that takes the name off the estimate.
  static const removeKey = Key('prepared_for_remove');

  /// Key of the row of the contact [contactId].
  static Key rowKey(String contactId) => Key('prepared_for_row_$contactId');

  /// Creates the sheet. It reads the [PreparedForBloc] above it.
  const PreparedForSheet({super.key});

  /// Opens the sheet and completes when it has closed.
  static Future<void> show({
    required BuildContext context,
    required PreparedForBloc Function() blocFactory,
    required PreparedForStarted start,
  }) => CoreQuickSheet.show<void>(
    context: context,
    useSafeArea: true,
    child: BlocProvider<PreparedForBloc>(
      create: (_) => blocFactory()..add(start),
      child: const PreparedForSheet(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colorTheme;
    final text = context.textTheme;
    return BlocConsumer<PreparedForBloc, PreparedForState>(
      listenWhen: (previous, current) => !previous.done && current.done,
      listener: (context, _) {
        if (ModalRoute.of(context)?.isCurrent ?? false) {
          Navigator.of(context).pop();
        }
      },
      builder: (context, state) {
        final rows = state.rows;
        final error = state.saveFailed
            ? l10n.previewRecipientSaveFailed
            : state.loadFailed
            ? l10n.previewRecipientLoadFailed
            : null;
        final list = SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: CoreSpacing.space4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: CoreSpacing.space4,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        l10n.previewRecipientSheetTitle,
                        style: text.titleMediumSemiBold.copyWith(
                          color: colors.textHeadline,
                        ),
                      ),
                    ),
                    const SizedBox(height: CoreSpacing.space2),
                    Text(
                      l10n.previewRecipientSheetSubtitle,
                      style: text.bodySmallRegular.copyWith(
                        color: colors.textBody,
                      ),
                    ),
                    const SizedBox(height: CoreSpacing.space6),
                    Text(
                      l10n.previewRecipientContactsLabel,
                      style: text.bodySmallSemiBold.copyWith(
                        color: colors.textBody,
                      ),
                    ),
                  ],
                ),
              ),
              if (rows != null && rows.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(CoreSpacing.space4),
                  child: Text(
                    l10n.previewRecipientEmpty,
                    key: emptyKey,
                    style: text.bodyMediumRegular.copyWith(
                      color: colors.textBody,
                    ),
                  ),
                ),
              for (final row in rows ?? const <PreparedForRow>[]) ...[
                _ContactRow(key: rowKey(row.contactId), row: row),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: CoreSpacing.space4,
                  ),
                  child: CoreDivider(),
                ),
              ],
              if (state.currentName != null)
                Semantics(
                  button: true,
                  child: InkWell(
                    key: removeKey,
                    onTap: () => context.read<PreparedForBloc>().add(
                      const PreparedForNameRemoved(),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: CoreSpacing.space4,
                        vertical: CoreSpacing.space3,
                      ),
                      child: Text(
                        l10n.previewRecipientRemove,
                        style: text.bodyLargeSemiBold.copyWith(
                          color: colors.textLink,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(child: list),
            if (error != null)
              Padding(
                padding: const EdgeInsets.all(CoreSpacing.space4),
                child: Semantics(
                  liveRegion: true,
                  child: CoreInlineErrorRow(message: error),
                ),
              ),
          ],
        );
      },
    );
  }
}

// TODO: [CA-1508] Use the CoreUI radio row. https://ripplearc.youtrack.cloud/issue/CA-1508
class _ContactRow extends StatelessWidget {
  static const double _avatarSize = CoreSpacing.space10;

  final PreparedForRow row;

  const _ContactRow({super.key, required this.row});

  @override
  Widget build(BuildContext context) {
    final colors = context.colorTheme;
    final text = context.textTheme;
    return MergeSemantics(
      child: Semantics(
        button: true,
        inMutuallyExclusiveGroup: true,
        checked: row.selected,
        child: InkWell(
          onTap: () => context.read<PreparedForBloc>().add(
            PreparedForNamePicked(row.name),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: CoreSpacing.space4,
              vertical: CoreSpacing.space3,
            ),
            child: Row(
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: _avatarSize,
                    height: _avatarSize,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: colors.backgroundBlueLight,
                      shape: BoxShape.circle,
                    ),
                    child: row.initials.isEmpty
                        ? CoreIconWidget(
                            icon: CoreIcons.person,
                            size: CoreIconSize.size24,
                            color: colors.iconDark,
                          )
                        : Text(
                            row.initials,
                            style: text.bodyMediumSemiBold.copyWith(
                              color: colors.iconDark,
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: CoreSpacing.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodyLargeMedium.copyWith(
                          color: colors.textHeadline,
                        ),
                      ),
                      if (row.detail.isNotEmpty)
                        Text(
                          row.detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodyMediumRegular.copyWith(
                            color: colors.textBody,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: CoreSpacing.space3),
                CoreIconWidget(
                  icon: row.selected ? CoreIcons.radioChecked : CoreIcons.radio,
                  size: CoreIconSize.size24,
                  color: row.selected ? colors.iconDark : colors.iconGrayMid,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
