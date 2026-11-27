import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/chat_failure.dart';
import '../../data/chat_repository.dart';
import '../../data/models.dart';

sealed class HistoryState extends Equatable {
  const HistoryState();

  @override
  List<Object?> get props => [];
}

class HistoryLoading extends HistoryState {
  const HistoryLoading();
}

class HistoryLoaded extends HistoryState {
  final List<ConversationSummary> conversations;

  const HistoryLoaded(this.conversations);

  @override
  List<Object?> get props => [conversations];
}

class HistoryEmpty extends HistoryState {
  const HistoryEmpty();
}

class HistoryError extends HistoryState {
  final String message;

  const HistoryError(this.message);

  @override
  List<Object?> get props => [message];
}

class HistoryCubit extends Cubit<HistoryState> {
  HistoryCubit(this._repository) : super(const HistoryLoading());

  final ChatRepository _repository;

  Future<void> load() async {
    if (state is! HistoryLoaded) emit(const HistoryLoading());
    try {
      final list = await _repository.getConversations();
      emit(list.isEmpty ? const HistoryEmpty() : HistoryLoaded(list));
    } on ChatFailure catch (f) {
      emit(HistoryError(f.message));
    }
  }

  /// Удалить диалог. Возвращает текст ошибки или null.
  Future<String?> delete(String id) async {
    try {
      await _repository.deleteConversation(id);
      await load();
      return null;
    } on ChatFailure catch (f) {
      return f.message;
    }
  }
}
