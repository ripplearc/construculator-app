import 'package:construculator/features/preview/presentation/bloc/company_name_bloc/company_name_bloc.dart';
import 'package:construculator/libraries/company/domain/repositories/company_letterhead_repository.dart';
import 'package:construculator/libraries/extensions/build_context_extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The sheet that sets the company name printed on documents.
// TODO: [CA-1647] List the draft estimates the name also goes on, show the message with Undo, and add the 60 character hint. https://ripplearc.youtrack.cloud/issue/CA-1647
// TODO: [CA-1698] Use the CoreUI sheet header with a close button. https://ripplearc.youtrack.cloud/issue/CA-1698
class CompanyNameSheet extends StatefulWidget {
  /// Key of the name field.
  static const fieldKey = Key('company_name_field');

  /// Key of the button that empties the field.
  static const clearKey = Key('company_name_clear');

  /// Key of the close button.
  static const closeKey = Key('company_name_close');

  /// Key of the Save button.
  static const saveKey = Key('company_name_save');

  /// Creates the sheet. It reads the [CompanyNameBloc] above it.
  const CompanyNameSheet({super.key});

  /// Opens the sheet and completes when it has closed.
  static Future<void> show({
    required BuildContext context,
    required CompanyNameBloc Function() blocFactory,
    required String? savedName,
  }) => CoreQuickSheet.show<void>(
    context: context,
    useSafeArea: true,
    child: BlocProvider<CompanyNameBloc>(
      create: (_) => blocFactory()..add(CompanyNameStarted(savedName)),
      child: const CompanyNameSheet(),
    ),
  );

  @override
  State<CompanyNameSheet> createState() => _CompanyNameSheetState();
}

class _CompanyNameSheetState extends State<CompanyNameSheet> {
  static const double _clearIconSize = CoreSpacing.space5;

  static const double _spacesAndIconsHeight = 168;
  static const double _textLinesHeight = 64;
  static const double _failureLineHeight = 64;

  final GlobalKey _bodyKey = GlobalKey();

  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: context.read<CompanyNameBloc>().state.text,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _heightToFit(BuildContext context, bool hasFailed) {
    final textHeight = MediaQuery.textScalerOf(context).scale(_textLinesHeight);
    final failure = hasFailed ? _failureLineHeight : 0;
    return _spacesAndIconsHeight + textHeight + failure;
  }

  void _changed(String text) =>
      context.read<CompanyNameBloc>().add(CompanyNameChanged(text));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colorTheme;
    final text = context.textTheme;
    return BlocConsumer<CompanyNameBloc, CompanyNameState>(
      listenWhen: (previous, current) =>
          previous.status != current.status ||
          previous.savedName != current.savedName,
      listener: (context, state) {
        if (state.status == CompanyNameStatus.saved) {
          if (ModalRoute.of(context)?.isCurrent ?? false) {
            Navigator.of(context).pop();
          }
        } else if (_controller.text != state.text) {
          _controller.text = state.text;
        }
      },
      builder: (context, state) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: LayoutBuilder(
          builder: (context, area) {
            final body = Padding(
              key: _bodyKey,
              padding: const EdgeInsets.fromLTRB(
                CoreSpacing.space4,
                0,
                CoreSpacing.space4,
                CoreSpacing.space4,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            l10n.previewCompanySheetTitle,
                            style: text.titleMediumSemiBold.copyWith(
                              color: colors.textHeadline,
                            ),
                          ),
                        ),
                      ),
                      CoreIconWidget(
                        key: CompanyNameSheet.closeKey,
                        icon: CoreIcons.cross,
                        color: colors.iconGrayMid,
                        size: CoreIconSize.size24,
                        padding: const EdgeInsets.all(CoreSpacing.space3),
                        semanticLabel: l10n.closeLabel,
                        onTap: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: CoreSpacing.space3),
                  CoreUnderlineTextField(
                    key: CompanyNameSheet.fieldKey,
                    label: l10n.previewCompanyFieldLabel,
                    hintText: l10n.previewCompanySheetTitle,
                    controller: _controller,
                    autofocus: true,
                    textInputAction: TextInputAction.done,
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(
                        CompanyLetterheadRepository.maxNameLength,
                      ),
                    ],
                    onChanged: _changed,
                    trailing: SizedBox.square(
                      dimension: CoreSpacing.space12,
                      child: state.text.isEmpty
                          ? null
                          : CoreIconWidget(
                              key: CompanyNameSheet.clearKey,
                              icon: CoreIcons.close,
                              color: colors.iconGrayMid,
                              size: _clearIconSize,
                              padding: const EdgeInsets.fromLTRB(
                                CoreSpacing.space12 -
                                    _clearIconSize -
                                    CoreSpacing.space1,
                                (CoreSpacing.space12 - _clearIconSize) / 2,
                                CoreSpacing.space1,
                                (CoreSpacing.space12 - _clearIconSize) / 2,
                              ),
                              semanticLabel: l10n.previewCompanyClearLabel,
                              onTap: () {
                                _controller.clear();
                                _changed('');
                              },
                            ),
                    ),
                  ),
                ],
              ),
            );
            final footer = Padding(
              padding: const EdgeInsets.all(CoreSpacing.space4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (state.status == CompanyNameStatus.failed) ...[
                    Semantics(
                      liveRegion: true,
                      child: CoreInlineErrorRow(
                        message: l10n.previewCompanySaveFailed,
                      ),
                    ),
                    const SizedBox(height: CoreSpacing.space6),
                  ],
                  CoreButton(
                    key: CompanyNameSheet.saveKey,
                    label: l10n.previewCompanySaveButton,
                    isDisabled: !state.canSave,
                    onPressed: () => context.read<CompanyNameBloc>().add(
                      const CompanyNameSaveRequested(),
                    ),
                  ),
                ],
              ),
            );
            final footerFits =
                area.maxHeight >=
                _heightToFit(context, state.status == CompanyNameStatus.failed);
            return footerFits
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Flexible(child: SingleChildScrollView(child: body)),
                      footer,
                    ],
                  )
                : SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [body, footer],
                    ),
                  );
          },
        ),
      ),
    );
  }
}
