import 'package:construculator/features/preview/domain/entities/company_name_change_entity.dart';
import 'package:construculator/features/preview/presentation/bloc/company_name_bloc/company_name_bloc.dart';
import 'package:construculator/features/preview/presentation/bloc/company_name_message_bloc/company_name_message_bloc.dart';
import 'package:construculator/features/preview/presentation/bloc/prepared_for_bloc/prepared_for_bloc.dart';
import 'package:construculator/features/preview/presentation/bloc/preview_bloc/preview_bloc.dart';
import 'package:construculator/features/preview/presentation/widgets/company_name_message_bar.dart';
import 'package:construculator/features/preview/presentation/widgets/company_name_sheet.dart';
import 'package:construculator/features/preview/presentation/widgets/detail_level_switch.dart';
import 'package:construculator/features/preview/presentation/widgets/document_letterhead.dart';
import 'package:construculator/features/preview/presentation/widgets/document_with_message.dart';
import 'package:construculator/features/preview/presentation/widgets/prepared_for_sheet.dart';
import 'package:construculator/features/preview/presentation/widgets/preview_bottom_bar.dart';
import 'package:construculator/features/preview/presentation/widgets/preview_document_view.dart';
import 'package:construculator/features/preview/presentation/widgets/preview_top_bar.dart';
import 'package:construculator/features/preview/presentation/widgets/send_status_notice.dart';
import 'package:construculator/libraries/extensions/build_context_extensions.dart';
import 'package:construculator/libraries/router/interfaces/app_router.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The document the client gets, with the switch that sets how much detail it
/// has.
///
/// The top bar, the level switch and the lines under it, and the bottom bar
/// stay in place. The document scrolls between them.
class PreviewPage extends StatefulWidget {
  /// Key of the loading indicator.
  static const loadingKey = Key('preview_loading');

  /// Key of the message shown when the document could not be loaded.
  static const failureKey = Key('preview_failure');

  /// Key of the button that loads the document again.
  static const retryKey = Key('preview_retry_button');

  /// The estimate to preview.
  final String estimateId;

  /// Used to go back.
  final AppRouter router;

  /// Creates the bloc the page reads. The page closes it.
  final PreviewBloc Function() blocFactory;

  /// Creates the bloc of the company name sheet.
  final CompanyNameBloc Function() companyNameBlocFactory;

  /// Creates the bloc of the message about the company name. The page closes
  /// it.
  final CompanyNameMessageBloc Function() companyNameMessageBlocFactory;

  /// Creates the bloc of the Prepared for sheet.
  final PreparedForBloc Function() preparedForBlocFactory;

  /// The Markup sheet above "Continue to send", or null while it is not built.
  final Widget? markupSheet;

  /// Creates the page.
  const PreviewPage({
    super.key,
    required this.estimateId,
    required this.router,
    required this.blocFactory,
    required this.companyNameBlocFactory,
    required this.companyNameMessageBlocFactory,
    required this.preparedForBlocFactory,
    this.markupSheet,
  });

  @override
  State<PreviewPage> createState() => _PreviewPageState();
}

class _PreviewPageState extends State<PreviewPage> {
  late final PreviewBloc _bloc;
  late final CompanyNameMessageBloc _messageBloc;
  final _documentScroll = ScrollController();
  final _companyLineFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _bloc = widget.blocFactory()..add(PreviewStarted(widget.estimateId));
    _messageBloc = widget.companyNameMessageBlocFactory();
  }

  @override
  void dispose() {
    _bloc.close();
    _messageBloc.close();
    _documentScroll.dispose();
    _companyLineFocus.dispose();
    super.dispose();
  }

  void _nameSaved(CompanyNameChange change, {required bool estimateWasSent}) {
    if (!mounted) return;
    _messageBloc.add(
      CompanyNameSaved(change, estimateWasSent: estimateWasSent),
    );
    if (_documentScroll.hasClients) _documentScroll.jumpTo(0);
  }

  // Another printed name is a new change, which ends the message.
  bool _isNewPreparedForName(PreviewState previous, PreviewState current) =>
      previous is PreviewLoaded &&
      current is PreviewLoaded &&
      previous.document.preparedForName != current.document.preparedForName;

  bool _undoOrRedoEnded(
    CompanyNameMessageState previous,
    CompanyNameMessageState current,
  ) => previous.isBusy && !current.isBusy && current.change != null;

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<PreviewBloc>.value(value: _bloc),
        BlocProvider<CompanyNameMessageBloc>.value(value: _messageBloc),
      ],
      child: BlocListener<CompanyNameMessageBloc, CompanyNameMessageState>(
        listenWhen: _undoOrRedoEnded,
        listener: (context, _) {
          if (ModalRoute.of(context)?.isCurrent ?? false) {
            DocumentLetterhead.focusControlOf(_companyLineFocus);
          }
        },
        child: _listeners(context),
      ),
    );
  }

  Widget _listeners(BuildContext context) {
    return BlocListener<PreviewBloc, PreviewState>(
      listenWhen: _isNewPreparedForName,
      listener: (context, _) =>
          _messageBloc.add(const CompanyNameMessageClosed()),
      child: BlocListener<PreviewBloc, PreviewState>(
        listenWhen: (_, current) =>
            current is PreviewLoaded && current.levelSaveFailure != null,
        listener: (context, _) => CoreToast.showError(
          context,
          context.l10n.previewLevelSaveFailed,
          context.l10n.closeLabel,
        ),
        child: Scaffold(
          backgroundColor: context.colorTheme.pageBackground,
          resizeToAvoidBottomInset: false,
          body: SafeArea(
            bottom: false,
            child: BlocBuilder<PreviewBloc, PreviewState>(
              builder: (context, state) => switch (state) {
                PreviewLoading() => _WithBackBar(
                  onBack: widget.router.pop,
                  child: const Center(
                    child: CoreLoadingIndicator(key: PreviewPage.loadingKey),
                  ),
                ),
                PreviewFailure() => _WithBackBar(
                  onBack: widget.router.pop,
                  child: _FailureView(
                    onRetry: () => _bloc.add(PreviewStarted(widget.estimateId)),
                  ),
                ),
                PreviewLoaded() => _LoadedView(
                  state: state,
                  onBack: widget.router.pop,
                  markupSheet: widget.markupSheet,
                  documentScroll: _documentScroll,
                  companyLineFocus: _companyLineFocus,
                  onEditCompanyName: () => CompanyNameSheet.show(
                    context: context,
                    blocFactory: widget.companyNameBlocFactory,
                    estimateId: widget.estimateId,
                    savedName: state.document.companyName,
                    onSaved: (change) => _nameSaved(
                      change,
                      estimateWasSent: state.sendStatus.isSent,
                    ),
                  ),
                  onEditPreparedFor: () => PreparedForSheet.show(
                    context: context,
                    blocFactory: widget.preparedForBlocFactory,
                    start: PreparedForStarted(
                      projectId: state.projectId,
                      estimateId: widget.estimateId,
                      currentName: state.document.preparedForName,
                    ),
                  ),
                ),
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _WithBackBar extends StatelessWidget {
  final VoidCallback onBack;
  final Widget child;

  const _WithBackBar({required this.onBack, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        PreviewTopBar(
          title: context.l10n.previewTitleUnnamed,
          status: null,
          onBack: onBack,
        ),
        Expanded(child: child),
      ],
    );
  }
}

class _LoadedView extends StatelessWidget {
  final PreviewLoaded state;
  final VoidCallback onBack;
  final Widget? markupSheet;

  final AsyncCallback onEditCompanyName;
  final AsyncCallback onEditPreparedFor;
  final ScrollController documentScroll;
  final FocusNode companyLineFocus;

  const _LoadedView({
    required this.companyLineFocus,
    required this.documentScroll,
    required this.onEditCompanyName,
    required this.onEditPreparedFor,
    required this.state,
    required this.onBack,
    required this.markupSheet,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final firstName = state.document.preparedForFirstName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PreviewTopBar(
          title: firstName == null
              ? l10n.previewTitleUnnamed
              : l10n.previewTitleNamed(firstName),
          status: state.sendStatus,
          onBack: onBack,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: CoreSpacing.space4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DetailLevelSwitch(
                level: state.level,
                recipientFirstName: firstName,
                onChanged: (level) => context.read<PreviewBloc>().add(
                  PreviewDetailLevelSelected(level),
                ),
              ),
              const SizedBox(height: CoreSpacing.space2),
              SendStatusNotice(status: state.sendStatus),
              const SizedBox(height: CoreSpacing.space2),
            ],
          ),
        ),
        Expanded(
          child: DocumentWithMessage(
            message: const CompanyNameMessageBar(),
            documentBuilder: (messageHeight) => PreviewDocumentView(
              document: state.document,
              scrollController: documentScroll,
              companyLineFocus: companyLineFocus,
              bottomRoom: messageHeight,
              onEditCompanyName: onEditCompanyName,
              onEditPreparedFor: onEditPreparedFor,
            ),
          ),
        ),
        PreviewBottomBar(
          markupSheet: markupSheet,
          // TODO: [CA-1177] Open the screen that picks how to send. https://ripplearc.youtrack.cloud/issue/CA-1177
          onContinue: () {},
        ),
      ],
    );
  }
}

class _FailureView extends StatelessWidget {
  final VoidCallback onRetry;

  const _FailureView({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(CoreSpacing.space4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.previewLoadFailed,
              key: PreviewPage.failureKey,
              textAlign: TextAlign.center,
              style: context.textTheme.bodyLargeRegular.copyWith(
                color: context.colorTheme.textHeadline,
              ),
            ),
            const SizedBox(height: CoreSpacing.space4),
            CoreButton(
              key: PreviewPage.retryKey,
              label: l10n.previewRetryButton,
              fullWidth: false,
              onPressed: onRetry,
            ),
          ],
        ),
      ),
    );
  }
}
