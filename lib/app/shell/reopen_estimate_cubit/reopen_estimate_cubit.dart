import 'package:construculator/features/estimation/domain/usecases/get_estimate_to_reopen_usecase.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Which estimate to show when the app opens again: the one holding the line
/// the phone closed the app on before it was added or saved. The state is
/// that estimate's id, or null while there is none to show.
///
/// It looks once per start of the app shell, so going back to Home from the
/// estimate does not open it again.
class ReopenEstimateCubit extends Cubit<String?> {
  final GetEstimateToReopenUseCase _getEstimateToReopen;
  bool _hasLooked = false;

  ReopenEstimateCubit({required this._getEstimateToReopen}) : super(null);

  /// Looks for the estimate to show, the first time it is called.
  Future<void> look() async {
    if (_hasLooked) return;
    _hasLooked = true;
    final estimateId = await _getEstimateToReopen();
    if (isClosed || estimateId == null) return;
    emit(estimateId);
  }
}
