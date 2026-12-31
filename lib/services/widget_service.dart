import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:nova_assistant/models/task.dart';
import 'package:nova_assistant/models/note.dart';
import 'package:nova_assistant/services/task_service.dart';
import 'package:nova_assistant/services/note_service.dart';
import 'package:nova_assistant/services/memory_service.dart';

class WidgetService {
  static WidgetService? _instance;
  static WidgetService get instance => _instance ??= WidgetService._();
  WidgetService._();

  static const MethodChannel _channel = MethodChannel(
    'dev.nova.assistant/widgets',
  );

  static const _tasksCountKey = 'tasks_count';
  static const _notesCountKey = 'notes_count';
  static const _memoryCountKey = 'memory_count';
  static const _modelStatusKey = 'model_status';
  static const _widgetActionKey = 'home_widget_action';

  StreamSubscription<List<Task>>? _tasksSubscription;
  StreamSubscription<List<Note>>? _notesSubscription;
  Timer? _widgetActionTimer;

  final _widgetActionController = StreamController<String>.broadcast();
  Stream<String> get widgetActionStream => _widgetActionController.stream;

  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    _listenForWidgetActions();

    await _updateAllStats();
    await _updateModelStatus('Ready');

    _tasksSubscription = TaskService.instance.tasksStream.listen((_) {
      updateStatsWidget();
    });

    _notesSubscription = NoteService.instance.notesStream.listen((_) {
      updateStatsWidget();
    });
  }

  bool _isSystemAction(String action) {
    return action.startsWith('android.') ||
        action == 'android.appwidget.action.APPWIDGET_UPDATE' ||
        action.startsWith('com.android.') ||
        action.startsWith('com.google.') ||
        action.isEmpty;
  }

  void _listenForWidgetActions() {
    _widgetActionTimer = Timer.periodic(const Duration(milliseconds: 500), (
      _,
    ) async {
      try {
        final action = await _getWidgetData(_widgetActionKey);
        if (action != null && action.isNotEmpty && !_isSystemAction(action)) {
          _widgetActionController.add(action);
          await _saveWidgetDataValue(_widgetActionKey, '');
        } else if (action != null &&
            action.isNotEmpty &&
            _isSystemAction(action)) {
          await _saveWidgetDataValue(_widgetActionKey, '');
        }
      } catch (_) {}
    });
  }

  Future<int> _getMemoryCount() async {
    try {
      final customMemories = await MemoryService.getCustomMemories();
      return customMemories.length;
    } catch (_) {
      return 0;
    }
  }

  Future<void> _updateAllStats() async {
    final tasksCount = TaskService.instance.tasks.length;
    final notesCount = NoteService.instance.notes.length;
    final memoryCount = await _getMemoryCount();

    await _saveWidgetData({
      _tasksCountKey: tasksCount,
      _notesCountKey: notesCount,
      _memoryCountKey: memoryCount,
    });
  }

  Future<void> updateStatsWidget() async {
    final actualTasksCount = TaskService.instance.tasks.length;
    final actualNotesCount = NoteService.instance.notes.length;
    final actualMemoryCount = await _getMemoryCount();

    await _saveWidgetData({
      _tasksCountKey: actualTasksCount,
      _notesCountKey: actualNotesCount,
      _memoryCountKey: actualMemoryCount,
    });

    try {
      await _updateWidget('widget.StatsWidgetProvider');
    } catch (e) {
      debugPrint('WidgetService.updateStatsWidget error: $e');
    }
  }

  Future<void> _updateModelStatus(String status) async {
    try {
      await _saveWidgetDataValue(_modelStatusKey, status);
      await _updateWidget('widget.AtAGlanceWidgetProvider');
    } catch (e) {
      debugPrint('WidgetService._updateModelStatus error: $e');
    }
  }

  Future<void> updateAllWidgets() async {
    await _updateAllStats();
    try {
      await Future.wait([
        _updateWidget('widget.QuickActionsWidgetProvider'),
        _updateWidget('widget.AtAGlanceWidgetProvider'),
        _updateWidget('widget.StatsWidgetProvider'),
      ]);
    } catch (e) {
      debugPrint('WidgetService.updateAllWidgets error: $e');
    }
  }

  Future<void> _saveWidgetData(Map<String, int> data) async {
    try {
      await Future.wait(
        data.entries.map((e) => _saveWidgetDataValue(e.key, e.value)),
      );
    } catch (e) {
      debugPrint('WidgetService._saveWidgetData error: $e');
    }
  }

  Future<void> _saveWidgetDataValue(String key, Object? value) async {
    await _channel.invokeMethod<void>('saveWidgetData', <String, Object?>{
      'key': key,
      'value': value,
    });
  }

  Future<String?> _getWidgetData(String key) async {
    final value = await _channel.invokeMethod<Object?>(
      'getWidgetData',
      <String, Object?>{'key': key},
    );
    if (value is String) {
      return value;
    }

    return value?.toString();
  }

  Future<void> _updateWidget(String androidName) async {
    await _channel.invokeMethod<void>('updateWidget', <String, Object?>{
      'androidName': androidName,
    });
  }

  void dispose() {
    _widgetActionTimer?.cancel();
    _tasksSubscription?.cancel();
    _notesSubscription?.cancel();
    _widgetActionController.close();
  }

  static void reset() {
    _instance?.dispose();
    _instance = null;
  }
}
