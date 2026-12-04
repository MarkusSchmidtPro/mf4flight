import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForOverriding;
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

import '../app_events/app_event.dart';
import '../enums.dart';
import '../locator.dart';
import 'command.dart';
import 'viewmodel_feedback_mixin.dart';

/// The base class for view models managing observable state, lifecycle, and event subscriptions.
///
/// Integrates [ViewModelNavigationMixin] and [ViewModelFeedbackMixin] to provide
/// navigation and UI feedback capabilities while maintaining cohesive state management.
abstract class ViewModel extends ChangeNotifier with ViewModelFeedbackMixin {
  static int _instanceID = 0;
  final int instanceID = _instanceID++;

  late final Logger logger;

  /// Create a new instance.
  ///
  /// [doNotInit] is there to prevent automatic [initAsync] execution.
  @protected
  ViewModel() : super() {
    logger = Logger("$runtimeType[$instanceID]");
    logger.finest(">CreateInstance() $state");
    runInitAsync();
  }

  /// The async initialization logic implemented in the inheriting class.
  @visibleForOverriding
  Future<void> initAsync() async {}


  /// Trigger the asynchronous loading process [initAsync],
  /// and update the [state] of the view model accordingly.
  /// Finally, safely call [notifyListeners].
  ///
  /// [state] becomes [ViewModelState.loading] until [initAsync] will have completed.
  /// Once initialization has been completed [state] becomes [ViewModelState.ready],
  /// and, provided the state is not become [ViewModelState.disposed] while initialization was
  /// running, [notifyListeners] is called.
  ///
  /// [runInitAsync] is called automatically when a new view-model instance is created.
  // void startInitAsync(  ) {
  //   state = ViewModelState.loading;
  //   initAsync().then((_) {
  //     // This may happen, when the async loader completes
  //     // after the view model's widgets has been disposed. For example,
  //     // on scrolling lists, a list widget might be disposed while
  //     // the view model is still laoding. THIS IS OK!
  //     if (state == ViewModelState.disposed) {
  //       logger.warning("DataLoader.asyncCompletion after dispose($instanceID)");
  //       return;
  //     }
  //
  //     state = ViewModelState.ready;
  //     // Notification is not required - not even allowed - on reload
  //     // because re-load is executed in a Widget's build.
  //     notifyListeners();
  //   });
  // }
  Future<void> runInitAsync() async {
    state = ViewModelState.loading;
    // do not notfyListeners()
    try {
      await initAsync();
    } catch (e, st) {
      if (state == ViewModelState.disposed) return;
      logger.severe("initAsync failed ($instanceID)", e, st);
      //state = ViewModelState.error; // if you have such a state
      notifyListeners();
      return;
    }

    // This may happen when the loader completes after the view model's
    // widgets have been disposed. THIS IS OK!
    if (state == ViewModelState.disposed) {
      logger.warning("DataLoader.asyncCompletion after dispose($instanceID)");
      // no notify if current view has been disposed!!
      return;
    }

    state = ViewModelState.ready;
    notifyListeners();
  }




  // region ViewModel State
  ViewModelState _state = ViewModelState.ready;

  /// Get the ViewModel's state.
  ///
  /// You can use this in the view to display a progress bar,
  /// for example, until the ViewModel is ready.
  /// ```dart
  /// body: pageVM.dataLoading
  ///             ? const Center(child: CircularProgressIndicator())
  ///             : _pageBody(context, pageVM),
  /// ```
  ViewModelState get state => _state;

  set state(ViewModelState value) {
    if (_state == value) return;
    _state = value;
  }

  bool get dataLoading => _state == ViewModelState.loading;

  // endregion

  final List<StreamSubscription> _appEventSubscriptions = [];

  /// Register a Global Event handler.
  ///
  /// Event handlers are automatically cancelled during [dispose].
  @protected
  void registerAppEventHandler<T extends AppEvent>(void Function(T event) handler) {
    _appEventSubscriptions.add(appEvents.subscribe<T>(this, handler));
    logger.finest("Subscription count=${_appEventSubscriptions.length}");
  }

  @mustCallSuper
  @override
  void dispose() {
    _state = ViewModelState.disposed;
    super.dispose();
    logger.finest(
      "Dispose Instance($instanceID, Event Subscription Count=${_appEventSubscriptions.length})",
    );
    for (var s in _appEventSubscriptions) {
      appEvents.unsubscribe(s);
    }
    _appEventSubscriptions.clear();
  }
}

/// Represents a command to navigate to another [targetView]
class NavigateCommand extends Command {
  NavigateCommand({required StatelessWidget targetView, VisualState state = VisualState.enabled})
      : super(() async => await showView(targetView), state: state);
}

/// Navigate to a widget view directly.
/// Pattern: https://www.notion.so/markusschmidtpro/Open-View-Navigate-to-page-93709bb5d0df47158387a97b1c41bd79#132f061dad8644b5a0c8de840275694b
FutureOr<TResult?> showView<TResult>(StatelessWidget view) async =>
    await navigator.push<TResult?>(MaterialPageRoute(builder: (_) => view));

void closeView<TResult>({TResult? result}) {
  /* Guards against using a BuildContext after the widget that owns
        it may have been removed from the screen.
        await pageVM.deleteFavorite.action() pauses the function while the deletion runs,
        which can take a moment, especially over a network. During that pause,
        the user could navigate away, the screen could be disposed, or the widget
        tree could otherwise change. If that happens,
        context no longer refers to a live widget in the tree.
     */
  if (!navigator.mounted) return;
  /* Closes the current route, the topmost screen in the navigation stack,
        and returns the user to the screen beneath it.

        You can also pass a value back to the previous screen, like Navigator.of(context).pop(true),
        and the caller can receive it as the result of its push call.
        That’s useful for signaling that something changed.
     */
  navigator.pop(result);
  // required notifyListeners() on the parent view!
}
