import 'dart:math' show max, min;

import 'package:animated_styled_widget/src/box_geometry.dart';
import 'package:animated_styled_widget/src/box_trace.dart';
import 'package:animated_styled_widget/src/growing_box.dart';
import 'package:animated_styled_widget/src/look.dart';
import 'package:animated_styled_widget/src/style.dart';
import 'package:animated_styled_widget/src/style_animation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

/// Lays out a box and its content like a [Container], and makes sure that it
/// never jumps while its style moves.
///
/// The size of a box can depend on its content and on its parent. So there
/// isn't always a style between two others that says how large the box is on
/// the way. It finds out where it moves to instead, and gets there from where
/// it was in the last frame.
abstract class RenderSmoothBox extends RenderShiftedBox
    implements GrowingBoxParent {
  RenderSmoothBox({
    required this.animation,
    required TextDirection? textDirection,
  })  : _textDirection = textDirection,
        super(null);

  /// What moves the box.
  final StyleAnimation animation;

  TextDirection? get textDirection => _textDirection;
  TextDirection? _textDirection;
  set textDirection(TextDirection? textDirection) {
    if (textDirection == _textDirection) return;
    _textDirection = textDirection;
    _markMoved();
  }

  /// What the box looks like at the moment.
  Style get style => _look.style;
  late Look _look = animation.look;
  int _motion = 0, _turns = 0;

  /// Called when the box or its content isn't where it was before.
  @protected
  void didMove();

  /// Takes over what the [animation] says.
  @mustCallSuper
  void update() {
    final StyleAnimation(:look, :now, :goal, :motion, :turns) = animation;
    // It has to find out where it starts before anything moves.
    final starts = motion != _motion &&
        (goal == null ||
            !haveSameLayout(now, goal) ||
            now.textStyle != goal.textStyle);
    if (starts || _isOnTheWay || !look.hasSameLayoutAs(_look)) {
      _markMoved(goesOn: motion == _motion && turns == _turns);
    }
    if (motion != _arrived && !animation.isMoving) {
      _arrived = motion;
      SchedulerBinding.instance.addPostFrameCallback((_) => _arrive());
    }
    if (animation.ends == null) _numbers.clear();
    _look = look;
    _motion = motion;
    _turns = turns;
    _checkTime();
  }

  /// The last motion that is over.
  int _arrived = 0;

  /// For some motions, such as fading in, nobody has to lay out the box. So all
  /// that it remembers can still be from the start. But now, it is where its
  /// style says, unless it still waits for its content.
  void _arrive() {
    if (animation.isMoving) return;
    for (final traces in [_lastPasses, _lastAnswers]) {
      for (final trace in traces) {
        if (!trace.isUnderWay) trace.isDirect = true;
      }
    }
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    animation.addListener(update);
    update();
  }

  @override
  void detach() {
    animation.removeListener(update);
    if (_nextFrame case final id?) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(id);
      _nextFrame = null;
    }
    _waiting.remove(this);
    _woken = const [];
    super.detach();
  }

  /// The time of this frame, in seconds, and that of the last one, if the box
  /// was already on its way then. If it was at rest until now, both are the
  /// same.
  double _time = 0, _lastTime = 0;

  void _checkTime() {
    final binding = SchedulerBinding.instance;
    // Somebody can also lay out a box when there is no frame.
    if (binding.schedulerPhase == SchedulerPhase.idle) return;
    final time = binding.currentFrameTimeStamp.inMicroseconds / 1e6;
    if (time == _time) return;
    _lastTime = animation.clock.isTicking ? _time : time;
    _time = time;
  }

  int? _nextFrame;

  /// Lays out the box again in the next frame, even if its style doesn't move
  /// any more.
  void _goOn() =>
      _nextFrame ??= SchedulerBinding.instance.scheduleFrameCallback((_) {
        _nextFrame = null;
        _markMoved();
        _wakeAgain();
      });

  /// Does the same because one of these [boxes] or something in the [content]
  /// can be somewhere else then.
  ///
  /// But if everything that is on the way stands still, the box only waits.
  /// Otherwise, the app would never stop drawing.
  void _goOnWith(List<RenderSmoothBox> boxes,
      [_Movement content = _Movement.none]) {
    bool isWaiting = content.goesOn;
    if (!content.standsStill) return _goOn();
    for (final box in boxes) {
      final StyleAnimation(:clock, :standsStill) = box.animation;
      if (box._hasSurprises || clock.isRunning && !clock.isMuted) {
        return _goOn();
      }
      isWaiting = isWaiting || standsStill;
    }
    isWaiting ? _wait() : _goOn();
  }

  /// The boxes that wait for others in them that stand still, for example below
  /// a page.
  static final _waiting = Set<RenderSmoothBox>.identity();
  static bool _isLooking = false;

  /// Lets the box go on after the next frame that the app draws anyway.
  ///
  /// Nobody tells it when something changes in there. But without a frame,
  /// nothing has changed. All boxes that wait do this together, so they never
  /// go on because of each other.
  void _wait() {
    _waiting.add(this);
    if (_isLooking) return;
    _isLooking = true;
    final SchedulerBinding(:addPostFrameCallback) = SchedulerBinding.instance;
    // The first of these is called after this frame.
    addPostFrameCallback((_) => addPostFrameCallback((_) {
          _isLooking = false;
          final boxes = [..._waiting];
          _waiting.clear();
          for (final box in boxes) {
            box._goOn();
          }
        }));
  }

  // What the box knows about its content.

  /// How large the content is with some constraints, as far as somebody had to
  /// know that in this frame or in the last one.
  ///
  /// There are only a few of them. So here, and for everything else that a box
  /// remembers, a list is faster than a map.
  var _sizes = <_Measured>[], _lastSizes = <_Measured>[];

  /// How large the content was in this frame and in the last one, for each
  /// reason to ask.
  var _sizesFor = <(int reason, Size size)>[],
      _lastSizesFor = <(int reason, Size size)>[];

  /// What has happened since the last frame.
  _Change _change = _Change.contentIsNew, _nextChange = _Change.contentIsNew;

  /// Whether this box moves, but its content stays the same.
  bool _hasOnlyMoved = false;

  /// What the boxes around the one that is laid out again hear about it.
  static _Change _news = _Change.contentIsNew;

  void _markMoved({bool goesOn = true}) {
    _hasOnlyMoved = true;
    _news = goesOn ? _Change.contentMoves : _Change.contentStarts;
    markNeedsLayout();
    _hasOnlyMoved = false;
    _news = _Change.contentIsNew;
  }

  /// This is also called by the content each time that it can have another
  /// size.
  @override
  void markNeedsLayout() {
    // What this box has said about itself stays true. If it forgot that, the
    // widgets around it would not hear from it any more when it changes.
    if (_waking == this) return;
    _wasAsked = false;
    if (_waking != null) {
      _isAwake = true;
    } else {
      final change = _hasOnlyMoved ? _Change.moves : _news;
      if (change.index > _nextChange.index) _nextChange = change;
      if (!_hasOnlyMoved) _forgetSizes();
      if (_isAwake) {
        _isAwake = false;
        _boxAround?.markNeedsLayout();
      }
    }
    _baselines.clear();
    super.markNeedsLayout();
  }

  /// Whether the box has been woken up. It has to be laid out again then, so
  /// nobody around it would hear any more that it has really changed.
  bool _isAwake = false;

  RenderSmoothBox? get _boxAround {
    RenderObject? node = parent;
    while (node != null && node is! RenderSmoothBox) {
      node = node.parent;
    }
    return node as RenderSmoothBox?;
  }

  void _forgetSizes() {
    _sizes.clear();
    _lastSizes.clear();
  }

  /// Where the box and its content are.
  BoxGeometry get geometry => _geometry;
  BoxGeometry _geometry = const BoxGeometry(Size.zero, Rect.zero, Rect.zero);

  /// See [BoxTrace.visibility].
  double get visibility => _visibility;
  double _visibility = 1;

  /// Whether the box is closed, or will be when it is there.
  ///
  /// Keyframes can also close it for a moment. That doesn't count.
  bool get closes => _closes;
  bool _closes = false;

  /// Whether the style closes the box at the moment. Without that, a box only
  /// has no size because nothing in it has one.
  bool get isClosedByStyle => switch (_latest) {
        null => false,
        BoxTrace(:final room) => _plan(style, room).closes,
      };

  /// Whether the box has to be laid out again when anything moves.
  bool _isOnTheWay = false;

  /// Why the box that is laid out at the moment is laid out, and why the boxes
  /// around it are.
  static int _reason = 0;

  /// This [reason] in a box that is laid out for a reason itself.
  ///
  /// On the web, a number has space for 17 of them. So only the last 16 count.
  static int _within(int reason) =>
      _reason % _Reason.most * _Reason.count + min(reason, _Reason.count - 1);

  static T _because<T>(int reason, T Function() layout) {
    final outer = _reason;
    _reason = _within(reason);
    try {
      return layout();
    } finally {
      _reason = outer;
    }
  }

  /// Whether a box around this one suddenly asks it something else, for example
  /// because it moves to another place now.
  ///
  /// For a box at rest, this makes no difference. But one that is on the way
  /// itself would be somewhere else at once, because it only knows how much it
  /// still has too much of. So it has to find a new way from where it is.
  static bool _isAskedAnew = false;

  static T _asking<T>(T Function() layout, {required bool isAnew}) {
    final outer = _isAskedAnew;
    _isAskedAnew = outer || isAnew;
    try {
      return layout();
    } finally {
      _isAskedAnew = outer;
    }
  }

  /// Where the box was each time that it was laid out in the last frame, and in
  /// this one.
  ///
  /// Some parents lay out a box more than once, with other constraints each
  /// time. One of them is a [RenderSmoothBox] that is on the way itself.
  ///
  /// Those of a box at rest stay here until something in it changes.
  final _lastPasses = <BoxTrace>[], _passes = <BoxTrace>[];

  /// The same for the other questions that a parent can ask.
  final _lastAnswers = <BoxTrace>[], _answers = <BoxTrace>[];

  /// The one of these [traces] that has this [BoxTrace.reason] and this
  /// [BoxTrace.number].
  static BoxTrace? _find(List<BoxTrace> traces, int reason, int number) {
    for (final trace in traces) {
      if (trace.reason == reason && trace.number == number) return trace;
    }
    return null;
  }

  bool _isCounting = false;

  /// Notices when this frame is over.
  void _countFrame() {
    _checkTime();
    if (_isCounting) return;
    _isCounting = true;
    if (animation.isAppearing) {
      // Until somebody has seen the box, it is always as if it was new.
      _shown = null;
      _lastPasses.clear();
    }
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _isCounting = false;
      // What it has said before stays true until something tells the parent to
      // ask again.
      final change = _passes.isEmpty ? _nextChange : _change;
      if (_passes.isNotEmpty) {
        _shown = _passes.last;
        _takeOver(_lastPasses, _passes, change);
        final sizes = _lastSizes..clear(), sizesFor = _lastSizesFor..clear();
        _lastSizes = _sizes;
        _sizes = sizes;
        _lastSizesFor = _sizesFor;
        _sizesFor = sizesFor;
      }
      _takeOver(_lastAnswers, _answers, change);
      _movementsFor.clear();
      // Everything that boxes do is about one frame.
      _movement = _contentInFrame = _Movement.none;
    });
  }

  /// Moves the traces of this frame to the [last] ones, and forgets what is
  /// over. The others get old.
  void _takeOver(List<BoxTrace> last, List<BoxTrace> traces, _Change change) {
    int left = 0;
    for (int i = 0; i < last.length; i++) {
      final trace = last[i];
      if (change == _Change.none &&
          _find(traces, trace.reason, trace.number) == null) {
        last[left++] = trace..isOld = true;
      }
    }
    last
      ..length = left
      ..addAll(traces);
    traces.clear();
  }

  /// What the last frame has shown.
  BoxTrace? _shown;

  /// Where the box starts if it appears, or null if somebody has already seen
  /// it. This asks where it [isBefore] with a style.
  BoxTrace? _start(BoxGeometry Function(Style style) isBefore) =>
      switch (animation.beforeFirst) {
        final style? when _shown == null => BoxTrace.first(isBefore(style)),
        _ => null,
      };

  BoxGeometry _placeBefore(Style style, BoxConstraints constraints,
      {bool isDry = false}) {
    final (width, height) = _firstAnswersIn(constraints, isDry: isDry);
    final room = _roomWith(constraints,
        width: _lengthOf(Axis.horizontal, width, isDry: isDry),
        height: _lengthOf(Axis.vertical, height, isDry: isDry));
    final open = _plan(animation.goal ?? this.style, room);
    final plan = _plan(style, constraints, open: open);
    // If there is something larger beside a closed box, its parent keeps it
    // open. But the content doesn't notice that.
    final closed = _plan(style, constraints.loosen(), open: open);
    return plan.place(_sizeOfContent(closed.closes ? closed : plan, _Reason.end,
        isDry: isDry));
  }

  /// The one of these [answers] that was given for this [reason], or for the
  /// one that is most like it.
  ///
  /// If a box around this one is where it moved to, it asks the same as before,
  /// but for another reason. Then this box goes on from what it said before.
  static T? _answerFor<T>(int reason, List<(int, T)> answers) {
    for (final (other, answer) in answers) {
      if (other == reason) return answer;
    }
    T? best;
    int? least;
    for (final (other, answer) in answers) {
      final difference = _differenceOf(reason, other);
      if (difference != null && (least == null || difference < least)) {
        (best, least) = (answer, difference);
      }
    }
    return best;
  }

  /// The pass of the last frame that is most like this one: the box was told
  /// something similar, for a similar reason.
  BoxTrace? _findSimilarPass(int number) {
    BoxTrace? best;
    double nearest = double.infinity;
    int least = 0;
    for (final pass in _lastPasses) {
      final difference =
          pass.number == number ? _differenceOf(_reason, pass.reason) : null;
      if (difference == null || pass.isOutdatedFor(constraints)) continue;
      final distance = _distanceOf(constraints, pass.constraints);
      if (best == null ||
          distance < nearest - BoxGeometry.visible ||
          distance < nearest + BoxGeometry.visible && difference < least) {
        (best, nearest, least) = (pass, distance, difference);
      }
    }
    return best;
  }

  /// How far all numbers of these constraints are apart. It counts as [noEnd]
  /// if only one of them has an end.
  static double _distanceOf(BoxConstraints a, BoxConstraints b,
      {double noEnd = 0}) {
    double of(double a, double b) => a == b
        ? 0
        : a.isFinite && b.isFinite
            ? (a - b).abs()
            : noEnd;
    return of(a.minWidth, b.minWidth) +
        of(a.maxWidth, b.maxWidth) +
        of(a.minHeight, b.minHeight) +
        of(a.maxHeight, b.maxHeight);
  }

  /// How different two reasons are, or null if they have nothing to do with
  /// each other. It counts more why the boxes around this one are laid out.
  static int? _differenceOf(int reason, int other) {
    int difference = 0;
    for (int place = 1; reason != other; place *= 4) {
      final own = reason % _Reason.count, its = other % _Reason.count;
      if (own != its) {
        final step =
            const [_Reason.now, _Reason.goal, _Reason.shown].indexOf(its);
        if (step < 0) return null;
        difference += (step + 1) * place;
      }
      reason ~/= _Reason.count;
      other ~/= _Reason.count;
    }
    return difference;
  }

  /// The plan for a [style]. If the box is closed with it, its content is as it
  /// was before, or as it is in the [open] box.
  BoxPlan _plan(Style style, BoxConstraints room, {BoxPlan? open}) {
    final hasChild = child != null;
    final kept = open == null ? _shown?.given : open.forChild;
    for (final plan in _plans) {
      if (plan.isFor(style, room,
          hasChild: hasChild, textDirection: _textDirection, kept: kept)) {
        return plan;
      }
    }
    final plan = BoxPlan(style, room,
        hasChild: hasChild, textDirection: _textDirection, kept: kept);
    if (_plans.length < 3) {
      _plans.add(plan);
    } else {
      _plans[_oldestPlan] = plan;
      _oldestPlan = (_oldestPlan + 1) % 3;
    }
    return plan;
  }

  /// The last plans. A box needs the same ones several times while it is laid
  /// out, and that for the end of its way also in the next frame.
  final _plans = <BoxPlan>[];
  int _oldestPlan = 0;

  /// The boxes that have only told how large they are.
  ///
  /// A box that is on the way asks its content for the size that it will have
  /// in the end, and shows it like it is now after that. If the boxes in it did
  /// the same each time, the work would double with every one of them.
  static final _measured = <RenderSmoothBox>[];
  bool _isMeasured = false;

  void _addToMeasured() {
    if (_isMeasured) return;
    _isMeasured = true;
    _measured.add(this);
  }

  /// The box that is about to lay these boxes out again, to show them.
  static RenderSmoothBox? _waking;

  /// Makes sure that these boxes are laid out again. They could have the same
  /// constraints as before, and then nobody would come back to them.
  void _wakeMeasured() {
    if (_measured.isEmpty) return;
    final boxes = [..._measured];
    _measured.clear();
    invokeLayoutCallback<BoxConstraints>((_) => _wake(boxes));
    if (!_wasAsked) return;
    _woken = boxes;
    _goOnWith([this, ...boxes]);
  }

  /// Lets everything from here to these [boxes] be laid out again, if they are
  /// still in this one.
  ///
  /// If nothing around a box depends on its size, it would only be laid out
  /// after all of that. But somebody could ask for the baseline of its text
  /// before.
  void _wake(List<RenderSmoothBox> boxes) => _onWaysFrom(boxes, (way) {
        for (final node in way) {
          node.markNeedsLayout();
        }
      });

  /// Tells [wake] what is on the way from each of these [boxes] to this one, if
  /// they are still in it.
  void _onWaysFrom(
      List<RenderSmoothBox> boxes, void Function(List<RenderObject> way) wake) {
    _waking = this;
    final way = <RenderObject>[];
    for (final box in boxes) {
      box._isMeasured = false;
      RenderObject? node = box;
      while (node != null && node != this) {
        way.add(node);
        node = node.parent;
      }
      if (node == this) wake(way);
      way.clear();
    }
    _waking = null;
  }

  /// Whether somebody has asked this box something, since it had to be laid
  /// out again.
  bool _wasAsked = false;

  /// The boxes that this one has woken after somebody had asked it something.
  ///
  /// If something changes in a widget that has only one size to choose from,
  /// only those around it hear from that that have asked for it. When a box
  /// wakes up, this is forgotten. So everything from here to such a widget is
  /// laid out again in the next frame, and then they can ask again.
  List<RenderSmoothBox> _woken = const [];

  void _wakeAgain() {
    if (_woken.isEmpty) return;
    final boxes = _woken;
    _woken = const [];
    _onWaysFrom(boxes, (way) {
      bool isAround = false;
      for (final node in way) {
        // From now on, nobody hears it any more if one of these widgets
        // changes. So their sizes could be others now.
        if (isAround && node is RenderSmoothBox) node._forgetSizes();
        if (node.sizedByParent || node.constraints.isTight) {
          node.parent!.markNeedsLayout();
          isAround = true;
        }
      }
      if (isAround) _forgetSizes();
    });
  }

  /// Lays out the content like it is now. Nothing comes after that in this
  /// frame.
  void _show(RenderBox child, BoxConstraints constraints) {
    _wakeMeasured();
    _layOut(child, constraints);
    // With only one size to choose from, the content doesn't tell any more when
    // it changes.
    if (constraints.isTight) _forgetSizes();
  }

  Size _layOut(RenderBox child, BoxConstraints constraints) {
    child.layout(constraints, parentUsesSize: true);
    _told = constraints;
    return child.size;
  }

  /// What the content was told when it was laid out for the last time.
  BoxConstraints? _told;

  /// How large the content is with this [plan].
  Size _sizeOfContent(BoxPlan plan, int reason, {required bool isDry}) {
    final child = this.child, constraints = plan.forChild;
    if (child == null) return Size.zero;
    if (isDry) {
      final size = _because(reason, () => child.getDryLayout(constraints));
      if (size.isFinite) return size;
      return Size(size.width.isFinite ? size.width : 0,
          size.height.isFinite ? size.height : 0);
    }
    final path = _within(reason);
    if (reason == _Reason.shown) {
      if (path == _Reason.shown) _wakeMeasured();
      return _because(reason, () => _layOut(child, constraints));
    }
    final before = _answerFor(path, _lastSizesFor);
    var measured = _known(constraints, before);
    if (measured == null) {
      final (size, movement) = _because(
          reason, () => _countMovement(() => _layOut(child, constraints)));
      measured = _Measured(constraints, size, movement, before);
      _sizes.add(measured);
    }
    _movement += measured.movement;
    final size = measured.size;
    final index = _sizesFor.indexWhere((known) => known.$1 == path);
    index < 0 ? _sizesFor.add((path, size)) : _sizesFor[index] = (path, size);
    return size;
  }

  /// How large the content is with these [constraints], if that is clear
  /// without laying it out again.
  ///
  /// A box in it can have different answers for the same question while it
  /// moves, because it didn't always start from the same place. So this is only
  /// the same question if it had the same answer in the last frame. But with
  /// too many of them, the work would grow with every box around it.
  _Measured? _known(BoxConstraints constraints, Size? before) {
    int count = 0;
    for (final measured in _sizes) {
      if (measured.constraints != constraints) continue;
      if (++count == 3 ||
          _difference(measured.before, before) < BoxGeometry.visible) {
        return measured;
      }
    }
    if (count > 0) return null;
    Size? size;
    for (final last in _lastSizes) {
      // Nothing in it has moved since then.
      if (last.constraints == constraints &&
          !last.movement.goesOn &&
          _difference(last.size, before) < BoxGeometry.visible) {
        size = last.size;
      }
    }
    size ??= _expectedSize(constraints);
    if (size == null) return null;
    final measured = _Measured(constraints, size, _Movement.none, before);
    _sizes.add(measured);
    return measured;
  }

  /// How different two sizes are, or 0 if nobody knows one of them.
  static double _difference(Size? a, Size? b) =>
      a == null || b == null ? 0 : (a - b as Offset).distance;

  /// What the boxes did that were laid out last, if they aren't in each other.
  static _Movement _movement = _Movement.none;

  /// What the content of this box did in this frame, each time that it was laid
  /// out or asked for something.
  _Movement _contentInFrame = _Movement.none;

  /// What this box did in a [trace], after its content did what [_movement]
  /// says.
  _Movement _ownMovement(BoxTrace trace, Offset way,
      {Offset rest = Offset.zero, bool startsAnew = false}) {
    final content = _movement;
    if (content.goesOn) _contentInFrame += content;
    return _Movement(way,
        goesOn: trace.goesOn,
        rest: rest,
        startsAnew: startsAnew,
        box: trace.isOnTheWay ? this : null,
        first: content.ifGoesOn);
  }

  /// How much the width and the height of this box have changed since the
  /// [last] trace, without anything that has suddenly changed.
  Offset _movementSince(BoxTrace last, BoxTrace trace) {
    if (trace.geometry.space == last.geometry.space) return Offset.zero;
    final change = trace.geometry.space - last.geometry.space as Offset;
    final way = Offset(change.dx.abs(), change.dy.abs());
    final isOnItsWay = animation.moment.left != 0 ||
        animation.goal == null ||
        trace.surprises.isNotEmpty;
    if (isOnItsWay) return way;
    // At rest, it only does what everything in it and around it does.
    final most = _movement.way + last.changeByRoom(trace.room, trace.base);
    return Offset(min(way.dx, most.dx), min(way.dy, most.dy));
  }

  /// Tells how far the boxes move that this [layout] is about.
  static (T, _Movement) _countMovement<T>(T Function() layout) {
    final others = _movement;
    _movement = _Movement.none;
    final result = layout(), movement = _movement;
    _movement = others;
    return (result, movement);
  }

  /// How large the content will be with these [constraints], if that is clear
  /// without asking it. A list could lose its place if it had to try another
  /// size.
  Size? _expectedSize(BoxConstraints constraints) {
    final last = _change.index < _Change.contentMoves.index ? _shown : null,
        given = last?.given;
    double? length(double min, double max,
            {double? before, double? least, double? most}) =>
        // What already takes all of the same space does it again.
        min == max || before == max && least == min && most == max ? max : null;
    final width = length(constraints.minWidth, constraints.maxWidth,
        before: last?.geometry.content.width,
        least: given?.minWidth,
        most: given?.maxWidth);
    final height = length(constraints.minHeight, constraints.maxHeight,
        before: last?.geometry.content.height,
        least: given?.minHeight,
        most: given?.maxHeight);
    return width == null || height == null ? null : Size(width, height);
  }

  /// The plans for all styles that the box is between, with the size that it
  /// has with each of them.
  List<(BoxPlan plan, Size size)>? _atEnds;

  /// A number for each [StyleEnd.kind]. It stays the same when others come and
  /// go, so that the boxes in this one know where they were the last time.
  final _numbers = <int, int>{};

  int _reasonFor(StyleEnd end) =>
      _Reason.end + (_numbers[end.kind] ??= _numbers.length);

  /// The plans for all styles that the box is between, each with its own room.
  List<BoxPlan> _plansOf(List<StyleEnd> ends, List<BoxConstraints> rooms) {
    final plans = [
      for (final (index, end) in ends.indexed) _plan(end.style, rooms[index]),
    ];
    return [
      for (final (index, plan) in plans.indexed)
        // Nobody could see the content of a closed box, so it looks like in
        // another one.
        !plan.closes
            ? plan
            : _plan(ends[index].style, rooms[index],
                open: plans.indexed
                    .where((other) => other.$1 != index)
                    .map((other) => other.$2)
                    .fold<BoxPlan?>(
                        null,
                        (open, other) =>
                            open == null || open.closes && !other.closes
                                ? other
                                : open)),
    ];
  }

  /// Where everything is with this [plan], for a style of this [kind].
  BoxGeometry _placeWith(
          BoxPlan plan, int kind, int reason, Questions questions,
          {required bool isDry}) =>
      plan.place(questions.sizeWith(plan.forChild, kind,
          () => _sizeOfContent(plan, reason, isDry: isDry)));

  /// Where everything is if the box is between several styles, and has to be
  /// laid out with all of them.
  BoxGeometry _between(
      List<StyleEnd> ends, List<BoxConstraints> rooms, Questions questions,
      {required bool isDry}) {
    final plans = _plansOf(ends, rooms);
    final places = [
      for (final (index, plan) in plans.indexed)
        _placeWith(plan, ends[index].kind, _reasonFor(ends[index]), questions,
            isDry: isDry),
    ];
    if (questions.areNew) {
      _atEnds = [
        for (final (index, plan) in plans.indexed)
          (plan, places[index].box.size),
      ];
    }
    return _mix(ends, places);
  }

  /// All [places] together, with as much of each as the [ends] say.
  static BoxGeometry _mix(List<StyleEnd> ends, List<BoxGeometry> places) {
    final first = places.first;
    BoxGeometry excess = BoxGeometry.none;
    for (int i = 1; i < places.length; i++) {
      excess =
          BoxGeometry.sum(excess, 1, places[i].minus(first), ends[i].share);
    }
    return first.plus(excess, 1);
  }

  /// Where the box was when a new motion took over from the one of the [last]
  /// frame, and how fast it still is then, if it was already on the way. Its
  /// surprises go on as before.
  (BoxGeometry, BoxGeometry?) _startAfter(BoxTrace last) {
    final moment = animation.breakOf(last.motion);
    final StyleAnimation(:startStyle, :startSpeed, :kept) = animation;
    final place = last.at(last.moment);
    if (moment == null || last.moment.left == 0) return (place, null);
    final speed = last.speedAt(moment);
    if (!last.isDirect) {
      return (last.at(moment), BoxGeometry.sum(speed, kept, speed, 0));
    }
    // It was where the style said.
    if (last.style == null || !_plan(startStyle, last.room).isGiven) {
      return (place, null);
    }
    BoxGeometry placeWith(Style style) =>
        _plan(style, last.room).place(last.base.content.size);
    const seconds = 1e-3;
    final base = placeWith(startStyle);
    final way = placeWith(startSpeed.after(startStyle, seconds)).minus(base);
    return (
      last.at(moment, base: base),
      BoxGeometry.sum(speed, kept, way, 1 / seconds)
    );
  }

  /// Where the box is now, if it was at the [last] place in the last frame.
  ///
  /// [measure] tells where it would be with a style, without any way to go. If
  /// it [isGiven], this doesn't depend on its content. If the last place is an
  /// answer to another question, the box [asksAnew]. That is also so if its
  /// parent has just started or stopped to give back what it asks for, and it
  /// [hasOtherRoom] now. And if it has just reached the [limits] of its parent,
  /// it stops there.
  ///
  /// This also counts the [_movement] of the content.
  BoxTrace _follow(
    BoxTrace? last, {
    required bool asksAnew,
    required bool isGiven,
    bool hasOtherRoom = false,
    BoxConstraints room = const BoxConstraints(),
    BoxConstraints? limits,
    required BoxGeometry Function(Style style, Questions questions) measure,
    required BoxGeometry Function(int reason, Questions questions) measureNow,
  }) {
    final StyleAnimation(:look, :goal, :moment, :letter, :fonts) = animation;
    final isSameMotion = last?.motion == animation.motion;
    // Whether the box is at rest, and neither this motion nor anything around it
    // moves it.
    final staysThere = last != null &&
        !isSameMotion &&
        !asksAnew &&
        last.isDirect &&
        !last.isOnTheWay &&
        last.room == room &&
        last.turns == animation.turns &&
        animation.staysInPlace;
    final isAnew = asksAnew ||
        !isSameMotion && !staysThere ||
        last?.turns != animation.turns;
    // Without a motion, the box is there at once.
    final isThere = moment.left == 0 && !isSameMotion;
    // If the box has another room, all that it still had too much of belongs to
    // its new way.
    final hasSurprises = !isThere && last != null && last.surprises.isNotEmpty;
    bool startsOver = hasOtherRoom && hasSurprises;

    Questions questions = Questions();
    bool hasAsked = false, findsNewWay = false;
    Offset rest = Offset.zero;
    BoxGeometry where(BoxGeometry Function(Questions questions) measure) {
      questions = Questions();
      final (base, movement) = _countMovement(
          () => _asking(isAnew: isAnew, () => measure(questions)));
      _movement += movement;
      rest = movement.rest;
      return base;
    }

    BoxGeometry whereWith(Style style) {
      hasAsked = true;
      return where((questions) => measure(style, questions));
    }

    BoxGeometry whereNow(int reason) {
      hasAsked = reason != _Reason.shown;
      return where((questions) => measureNow(reason, questions));
    }

    // If the box should have been somewhere else than it is now, that is
    // because something has suddenly changed.
    BoxTrace trace(BoxGeometry base,
        {bool isDirect = true,
        Offset pace = Offset.zero,
        Excess? excess,
        BoxGeometry? speed,
        Size? share,
        BoxGeometry? expected}) {
      BoxTrace after(List<Surprise> surprises) => BoxTrace(base,
          motion: animation.motion,
          turns: animation.turns,
          jolts: animation.jolts,
          fonts: fonts,
          cuts: animation.cuts,
          moment: moment,
          letter: letter,
          isDirect: isDirect,
          pace: pace,
          excess: excess,
          speed: speed,
          share: share ?? moment.share,
          surprises: surprises.isEmpty
              ? surprises
              : [
                  for (final surprise in surprises)
                    if (!surprise.excess.isNothing && surprise.left(_time) > 0)
                      surprise,
                ],
          time: _time)
        ..answers = questions.answers
        ..rest = rest
        ..hasAsked = hasAsked
        ..look = look
        ..isByKeyframes = goal == null
        ..startsAnew = !findsNewWay && _movement.startsAnew;

      final before = last == null || isThere || startsOver
          ? const <Surprise>[]
          : last.surprises;
      if (expected == null) return after(before);
      final now = after(const []).geometry;
      return after(
          [...before, Surprise(expected.minus(now), since: _lastTime)]);
    }

    if (last == null) return trace(whereNow(_Reason.shown));

    // Whether keyframes move the content of the box. Then a line of text can
    // also break in there.
    final movesContent = last.isDirect &&
        !isGiven &&
        !asksAnew &&
        (goal == null || last.isByKeyframes) &&
        last.cuts == animation.cuts &&
        (letter != last.letter ||
            fonts != last.fonts ||
            last.look != null && !look.hasSameLayoutAs(last.look!));
    // If the box could still be somewhere else than that, this is not how it is
    // shown. When it is there, it goes on like that until its content also is.
    final reason =
        movesContent || isSameMotion && (last.isUnderWay || !last.isDirect)
            ? _Reason.now
            : _Reason.shown;

    // Where the box would be now if its content had only done what its letters
    // have. It can grow just like them, but nothing in it has to.
    BoxGeometry expectedInsteadOf(BoxGeometry base) {
      BoxGeometry ifGrown(Size growth) {
        final before = Questions.asBefore(last.answers,
            now: questions.answers, growth: growth);
        return last.isDirect || goal == null
            ? measureNow(_Reason.now, before)
            : measure(goal, before);
      }

      const none = Size(1, 1);
      final growth = last.growthTo(letter), same = ifGrown(none);
      return growth == none ? same : base.clampBetween(same, ifGrown(growth));
    }

    // How fast the box goes along with what the content has done to this
    // [base], and where it is then, if that isn't all of it.
    (Offset, BoxGeometry?) goAlongTo(BoxGeometry base) {
      if (last.isDirect
          ? !movesContent
          : base.distanceTo(last.base) < BoxGeometry.visible) {
        return (Offset.zero, null);
      }
      final (pace, next) = last.follow(base, expectedInsteadOf(base),
          movement: _movement.way + last.changeByRoom(room, base),
          isSudden: fonts != last.fonts);
      return (pace, next == null ? null : last.at(moment, base: next));
    }

    BoxGeometry? base;
    if (staysThere) {
      // Then it goes along with the boxes in it, as it did before. But if
      // anything else has changed, it moves there.
      final now = whereNow(reason), before = last.base;
      final Offset(:dx, :dy) = _movement.way;
      bool isAlong(Rect a, Rect b) =>
          max((a.left - b.left).abs(), (a.right - b.right).abs()) <
              dx + BoxGeometry.visible &&
          max((a.top - b.top).abs(), (a.bottom - b.bottom).abs()) <
              dy + BoxGeometry.visible;
      if (isAlong(Offset.zero & now.space, Offset.zero & before.space) &&
          isAlong(now.box, before.box) &&
          isAlong(now.content, before.content)) {
        return trace(now);
      }
    }
    if (moment.left == 0 && !startsOver) {
      base = whereNow(reason);
      // If the box still catches up with its content, it may have to be
      // somewhere else now, because its parent asks for something else. Or a
      // box in it finds a new way. That one starts from where everybody has
      // seen it, and there the rest is already included.
      startsOver = asksAnew = hasSurprises &&
          (_movement.startsAnew ||
              asksAnew && base.distanceTo(last.base) >= BoxGeometry.visible);
      if (!startsOver) {
        // A line of text can also break when the letters are as large as they
        // get.
        final (pace, expected) = last.jolts == animation.jolts
            ? goAlongTo(base)
            : (Offset.zero, last.base);
        return trace(base,
            pace: pace, expected: isSameMotion ? expected : null);
      }
    }
    // If keyframes have said where the box is, and still do, it is already
    // there. A new motion of its style is only one more thing that they are
    // laid over.
    final goesOn = isSameMotion ||
        goal == null &&
            last.isDirect &&
            !last.isOnTheWay &&
            animation.isWayClear;
    bool isDirect = goal == null;
    if (goesOn && last.turns == animation.turns && !asksAnew) {
      isDirect = isDirect || last.isDirect;
      base = isDirect ? whereNow(reason) : whereWith(goal);
      if (!last.isOnTheWay || !_movement.startsAnew) {
        final (pace, expected) = goAlongTo(base);
        return trace(base,
            isDirect: last.isDirect,
            pace: pace,
            excess:
                last.excessOver(base, room, _plan(goal ?? style, room), moment),
            speed: last.speed,
            share: last.share,
            expected: expected);
      }
      asksAnew = true;
    }
    findsNewWay = true;

    // If keyframes have suddenly taken over a part of the size, that part was
    // still up to the box before.
    var (start, speed) = isSameMotion
        ? (last.at(moment.withShare(last.moment.share)), null)
        : _startAfter(last);
    if (last.fit case final fit?) start = start.plus(fit, 1);
    if (startsOver) start = start.plus(last.surprisesAt(_time), 1);

    if (base == null && goal != null && isGiven) {
      // If everything between both styles is a number, the style says it all.
      final now = whereNow(_Reason.now);
      if (start.distanceTo(now) < BoxGeometry.visible) return trace(now);
    }
    base ??= isDirect ? whereNow(_Reason.now) : whereWith(goal!);
    if (limits != null) {
      start = start.constrainedTo(limits).clampBetween(start, base);
    } else if (isSameMotion &&
        last.turns == animation.turns &&
        !last.isDirect &&
        last.fit == null &&
        last.base.distanceTo(base) < BoxGeometry.visible) {
      // The answer is still the same one.
      return trace(base,
          isDirect: false,
          excess: last.excess,
          speed: last.speed,
          share: last.share);
    }

    // Nobody has seen the content of an empty box, or new content. So it can be
    // as large as it will be from the start. But if there only was no space for
    // its height, there is more and more of it to see.
    final BoxGeometry(:space, :box, :content) = start;
    final seen = last.geometry;
    if (child != null && (seen.box.isEmpty || seen.content.isEmpty)) {
      final Size(:width, :height) = base.content.size;
      final hadNoHeight =
          last.given != null && !seen.box.isEmpty && last.inside.height <= 0;
      final place = _plan(goal ?? style, room).placeContent(
          Size(width, hadNoHeight ? content.height : height), box.size);
      start = BoxGeometry(space, box, place, base.anchor);
    } else {
      // The content goes on from where it was, and as large as it was. If it
      // gets another size now, one point of it still stays there. In a box that
      // stretches it, that is the corner where it starts.
      final plan = goal == null ? null : _plan(goal, room);
      final isStretched = plan != null && plan.childAlignment == null;
      start = BoxGeometry(
          space,
          box,
          last.seenOnTheWay(content, goal: base.content),
          isStretched ? plan.anchor : start.anchor);
    }
    if (isSameMotion && !asksAnew || moment.left < 0.2) {
      // With next to nothing left, the least bit too much could become a lot.
      return trace(base, isDirect: isDirect, speed: speed, expected: start);
    }
    final excess = start.minus(base);
    if (speed != null) {
      // If the box goes back, it is already on its way.
      speed =
          BoxGeometry.sum(speed, 1, excess, -moment.leftSpeed / moment.left);
    }
    return trace(base,
        isDirect: isDirect,
        excess: excess.isNothing ? null : (excess, at: moment.left),
        speed: speed == null || speed.isNothing ? null : speed);
  }

  /// The answer of the box that a parent only gives back with this [length].
  ///
  /// Some parents find out how wide or high a box wants to be, and then tell it
  /// to be like that. On the way to another size, this is a bit more or less
  /// than the box will need in the end. If the parent [didBefore], and the box
  /// isn't there yet, it still does that when the answer is already the one for
  /// the end.
  ///
  /// If something has suddenly changed, the box asks for less than what its
  /// content already needs. Then it can also get a bit more, and still not
  /// enough. So it is if the box appears beside something larger.
  BoxTrace? _ownAnswer(Axis axis, double length, {required bool didBefore}) {
    if (_answers.isEmpty || !length.isFinite) return null;
    final isNew = animation.isInFirstMotion && _isGivenBack(axis);
    final (a, b) = switch (axis) {
      Axis.horizontal => (_Question.minWidth, _Question.maxWidth),
      Axis.vertical => (_Question.minHeight, _Question.maxHeight),
    };
    BoxTrace? nearest;
    double least = double.infinity;
    // Both answers can be the same for a while, although they go to different
    // places. Most parents then mean the larger one. The other one has to be
    // nearer by more than what gets lost when numbers are added.
    final smallest = _knownAnswersTo(a);
    for (final answer in _knownAnswersTo(b).followedBy(smallest)) {
      double asked = answer.geometry.space.width;
      for (final BoxTrace(:constraints, :geometry) in smallest) {
        // It never asks for less than its least size.
        if (constraints == answer.constraints) {
          asked = max(asked, geometry.space.width);
        }
      }
      final rest = (length - asked).abs();
      if (rest < least - 1e-6 &&
          (rest < BoxGeometry.visible ||
              (answer.surprises.isNotEmpty || isNew) &&
                  length > asked &&
                  length < answer.base.space.width)) {
        nearest = answer;
        least = rest;
      }
    }
    return nearest != null && (nearest.isOnTheWay || didBefore)
        ? nearest
        : null;
  }

  /// What the box has said to this [question] in this frame, for the reason
  /// that it has now.
  Iterable<BoxTrace> _answersTo(_Question question) => _answers
      .where((answer) => answer.reason == _reason && question.isOf(answer));

  /// What the parent knows about this [question].
  ///
  /// It can also have asked it only for another reason. If a box around this
  /// one is on its way, that one asks for how large everything will be in the
  /// end. But then it shows this box as large as it is now.
  Iterable<BoxTrace> _knownAnswersTo(_Question question) {
    final answers = _answersTo(question);
    return answers.isEmpty ? _answers.where(question.isOf) : answers;
  }

  BoxTrace? _ownWidth(double width, {bool didBefore = false}) =>
      _ownAnswer(Axis.horizontal, width, didBefore: didBefore);
  BoxTrace? _ownHeight(double height, {bool didBefore = false}) =>
      _ownAnswer(Axis.vertical, height, didBefore: didBefore);

  /// Whether the box has just come to a limit of its parent, which now gives it
  /// this [length] instead of what it has asked for.
  ///
  /// If that isn't on its way from the [last] length to there, it is the parent
  /// that has suddenly changed.
  bool _hasReached(double length, double last, _Question a, _Question b) {
    // Its least and its largest size can be far apart. It had the one that is
    // nearer to the last length.
    double? asked;
    for (final answer in _knownAnswersTo(a).followedBy(_knownAnswersTo(b))) {
      final width = answer.geometry.space.width;
      if (asked == null || (width - last).abs() < (asked - last).abs()) {
        asked = width;
      }
    }
    // The parent can also move a bit.
    return asked != null &&
        length > min(last, asked) - 1 &&
        length < max(last, asked) + 1;
  }

  /// The [length] that a parent will really give this box along the [axis] if
  /// the box asks for this one.
  ///
  /// An [IntrinsicWidth] can't be wider than its own parent lets it be. If the
  /// box didn't know that, its text would be in one line on the way to there,
  /// and only break in the end.
  double _lengthWithin(Axis axis, double length, {required bool isDry}) {
    (double, double) of(BoxConstraints constraints) => switch (axis) {
          Axis.horizontal => (constraints.minWidth, constraints.maxWidth),
          Axis.vertical => (constraints.minHeight, constraints.maxHeight),
        };
    // While the box is laid out, it knows its own constraints, and so does
    // everything around it. But a question can come before that.
    bool isLaidOut(RenderBox box) => !isDry || box.hasSize;
    if (!isLaidOut(this)) return length;
    final own = of(constraints).$2;
    // How much of its length the widgets in between keep, like a padding.
    double kept = 0;
    RenderObject? node = parent;
    while (node is RenderBox && isLaidOut(node)) {
      final (least, most) = of(node.constraints);
      // On the way, both can also be the same except for a rounding error.
      if (most - least >= BoxGeometry.visible) {
        final givesBack = switch (axis) {
          Axis.horizontal => node is RenderIntrinsicWidth,
          Axis.vertical => node is RenderIntrinsicHeight,
        };
        return givesBack
            ? clampDouble(length, max(0, least - kept), max(0, most - kept))
            : length;
      }
      kept = most - own;
      node = node.parent;
    }
    return length;
  }

  /// The length that the box really gets in the end if its parent gives back
  /// this [answer].
  double? _lengthOf(Axis axis, BoxTrace? answer,
          {int? end, required bool isDry}) =>
      answer == null
          ? null
          : _lengthWithin(axis, answer.lengthAt(end), isDry: isDry);

  /// Whether the next [IntrinsicWidth] or [IntrinsicHeight] around the box has
  /// only one length along this [axis] to choose from. Then it can't give the
  /// box what that asks for.
  bool _isParentTold(Axis axis, {required bool isDry}) {
    RenderObject? node = parent;
    while (node is RenderBox && (!isDry || node.hasSize)) {
      final BoxConstraints(:minWidth, :maxWidth, :minHeight, :maxHeight) =
          node.constraints;
      final (rest, givesBack) = switch (axis) {
        Axis.horizontal => (maxWidth - minWidth, node is RenderIntrinsicWidth),
        Axis.vertical => (maxHeight - minHeight, node is RenderIntrinsicHeight),
      };
      if (rest >= BoxGeometry.visible) return false;
      if (givesBack) return true;
      node = node.parent;
    }
    return false;
  }

  /// The answers that the parent only gives back with these [constraints], if
  /// there were none before.
  (BoxTrace? width, BoxTrace? height) _firstAnswersIn(
          BoxConstraints constraints,
          {required bool isDry}) =>
      _answers.isEmpty
          ? (null, null)
          : (
              _isParentTold(Axis.horizontal, isDry: isDry)
                  ? null
                  : _ownWidth(constraints.maxWidth),
              _isParentTold(Axis.vertical, isDry: isDry)
                  ? null
                  : _ownHeight(constraints.maxHeight)
            );

  /// The same, if the box is somewhere else than in the [last] frame.
  (BoxTrace? width, BoxTrace? height) _ownAnswersIn(
      BoxConstraints constraints, BoxTrace? last,
      {required bool asksAnew, required bool isDry}) {
    if (_answers.isEmpty) return (null, null);
    if (last == null || last.isFirst) {
      return _firstAnswersIn(constraints, isDry: isDry);
    }
    BoxTrace? width = _ownWidth(constraints.maxWidth,
        didBefore: last.isOnTheWay && last.ownsWidth);
    BoxTrace? height = _ownHeight(constraints.maxHeight,
        didBefore: last.isOnTheWay && last.ownsHeight);
    // If something else tells the parent how large it is, that can also be the
    // same as the answer only for a moment. So it has to be from the start.
    final isSameMotion = last.motion == animation.motion;
    bool isMeant(BoxTrace answer, Axis axis) =>
        !isSameMotion ||
        answer.reason == _reason && !_isParentTold(axis, isDry: isDry);
    if (width != null && !last.ownsWidth && !isMeant(width, Axis.horizontal)) {
      width = null;
    }
    if (height != null && !last.ownsHeight && !isMeant(height, Axis.vertical)) {
      height = null;
    }
    // Until now, the parent can also have given it more or less than it had
    // asked for. Then the box can be far away from its answer, and still has to
    // go the rest of the way.
    bool isAlongWith(BoxTrace answer, double now,
        {required double before, required double given, required double step}) {
      const most = 3 * BoxGeometry.visible;
      final isSameMotion = answer.motion == last.motion;
      final start = isSameMotion ? null : answer.start;
      final asked = start?.length ??
          _findSimilarAnswer(_Question.of(answer), answer.constraints,
                  reason: last.reason)
              ?.geometry
              .space
              .width;
      // But if it was anywhere between the last answer and this one, it doesn't
      // have to move faster than they do.
      if (asked != null &&
          before > min(asked, now) - most &&
          before < max(asked, now) + most) {
        return true;
      }
      // And if the parent hasn't given it the last answer, and nothing else is
      // new, the box follows at once. This moves it by a [step] anyway. So it
      // can also go to its answer, if that isn't farther.
      return isSameMotion &&
          !asksAnew &&
          (asked == null || (asked - given).abs() > most) &&
          (now - before).abs() < step.abs() + most;
    }

    final Size(width: wide, height: high) = last.geometry.space;
    final BoxConstraints(maxWidth: widest, maxHeight: highest) = last.room;
    final step =
        constraints.constrain(last.base.space) - last.base.space as Offset;
    if (width != null &&
        !last.ownsWidth &&
        !isAlongWith(width, constraints.maxWidth,
            before: wide, given: widest, step: step.dx)) {
      width = null;
    }
    if (height != null &&
        !last.ownsHeight &&
        !isAlongWith(height, constraints.maxHeight,
            before: high, given: highest, step: step.dy)) {
      height = null;
    }
    return (width, height);
  }

  /// These [constraints], but with what the box itself wants to have there, if
  /// it has a [width] or a [height] of its own.
  static BoxConstraints _roomWith(BoxConstraints constraints,
          {required double? width, required double? height}) =>
      width == null && height == null
          ? constraints
          : BoxConstraints(
              minWidth: width == null || !constraints.hasTightWidth
                  ? min(constraints.minWidth, width ?? double.infinity)
                  : width,
              maxWidth: width ?? constraints.maxWidth,
              minHeight: height == null || !constraints.hasTightHeight
                  ? min(constraints.minHeight, height ?? double.infinity)
                  : height,
              maxHeight: height ?? constraints.maxHeight,
            );

  /// Whether the box would have been at the same place in the [last] frame with
  /// the constraints that it has now. This needs a style that says it all.
  bool _wasAlreadyIn(BoxConstraints room, BoxTrace last) {
    final style = last.style;
    if (style == null || !last.isDirect) return false;
    final plan = _plan(style, room);
    if (!plan.isGiven) return false;
    final BoxGeometry(:space, :box) = plan.place(Size.zero);
    final BoxGeometry(:content, :anchor) = last.base;
    return last.base.distanceTo(BoxGeometry(space, box, content, anchor)) <
        BoxGeometry.visible;
  }

  BoxTrace _followLayout(BoxTrace? last, BoxConstraints constraints,
      {required bool asksAnew, bool isDry = false}) {
    final (ownWidth, ownHeight) =
        _ownAnswersIn(constraints, last, asksAnew: asksAnew, isDry: isDry);
    final ownsWidth = ownWidth != null, ownsHeight = ownHeight != null;
    BoxConstraints roomAt(int? end) => _roomWith(constraints,
        width: _lengthOf(Axis.horizontal, ownWidth, end: end, isDry: isDry),
        height: _lengthOf(Axis.vertical, ownHeight, end: end, isDry: isDry));
    final room = roomAt(null), ends = animation.ends;
    final rooms =
        ends == null ? null : [for (int i = 0; i < ends.length; i++) roomAt(i)];
    final plan = _plan(style, room);
    BoxConstraints? limits;
    bool hasOtherRoom = false;
    if (last != null) {
      final Size(:width, :height) = last.geometry.space;
      if (last.ownsWidth &&
          !ownsWidth &&
          _hasReached(constraints.maxWidth, width, _Question.minWidth,
              _Question.maxWidth)) {
        limits = constraints.widthConstraints();
      }
      if (last.ownsHeight &&
          !ownsHeight &&
          _hasReached(constraints.maxHeight, height, _Question.minHeight,
              _Question.maxHeight)) {
        limits = (limits ?? const BoxConstraints())
            .enforce(constraints.heightConstraints());
      }
      hasOtherRoom =
          last.ownsWidth != ownsWidth || last.ownsHeight != ownsHeight;
      if ((asksAnew || hasOtherRoom) && _wasAlreadyIn(room, last)) {
        asksAnew = hasOtherRoom = false;
      }
    }
    return _follow(
      last,
      asksAnew: asksAnew || hasOtherRoom,
      hasOtherRoom: hasOtherRoom,
      isGiven: ends == null && plan.isGiven,
      room: room,
      limits: limits,
      measure: (style, questions) => _placeWith(
          _plan(style, room), Look.kindOf(style), _Reason.goal, questions,
          isDry: isDry),
      measureNow: (reason, questions) => ends == null
          ? _placeWith(plan, Look.kindOf(style), reason, questions,
              isDry: isDry)
          : _between(ends, rooms!, questions, isDry: isDry),
    )
      ..style = animation.goal == null ? null : style
      ..room = room
      ..rooms = rooms
      ..ownsWidth = ownsWidth
      ..ownsHeight = ownsHeight
      ..hadLessWidth = ownWidth?.start?.isLess ?? false
      ..hadLessHeight = ownHeight?.start?.isLess ?? false;
  }

  @override
  void performLayout() {
    _countFrame();
    _isAwake = false;
    final others = _movement;
    _movement = _Movement.none;
    final child = this.child, constraints = this.constraints;
    if (_passes.isEmpty) {
      _change = _nextChange;
      _nextChange = _Change.none;
    }

    int number = 0;
    while (_find(_passes, _reason, number) != null) {
      number++;
    }
    // If the parent had only asked for the first one, and now asks for it with
    // another reason, this is the next one.
    int before = 0;
    while (_find(_lastPasses, _reason, before)?.wasOnlyAsked ?? false) {
      before++;
    }
    BoxTrace? own = _find(_lastPasses, _reason, number + before);
    // The parent can also ask more often than in the last frame, for example
    // because it has moved itself since then. That's the same once more.
    for (int i = number; own == null && i >= 0; i--) {
      own = _find(_lastPasses, _reason, i);
    }
    // Otherwise it starts from what it did for a similar reason, or from what
    // was shown. That is also so if it has been told something else since then.
    if (own != null && own.isOutdatedFor(constraints)) own = null;
    BoxTrace? last = own;
    if (last == null) {
      last = _findSimilarPass(number);
      last?.wasOnlyAsked = true;
    }
    last ??= _shown ?? _start((style) => _placeBefore(style, constraints));

    _atEnds = null;
    final trace =
        _followLayout(last, constraints, asksAnew: own == null || _isAskedAnew);
    trace.fitInto(constraints, isNew: animation.isInFirstMotion);
    final goal = animation.goal, now = _plan(style, trace.room);
    final plan = goal == null ? now : _plan(goal, trace.room);
    trace.fade(last, _atEnds ?? [(plan, trace.base.box.size)]);
    final isShown = _reason == _Reason.shown;
    trace.goOnAfter(last, contentGoesOn: _movement.goesOn);
    if (child != null) {
      // The box can already be where it moves to, while its style is still on
      // the way.
      final shown = trace.isUnderWay || trace.isDirect ? now : plan;
      trace
        ..inside = shown.padding.deflateSize(trace.geometry.box.size)
        ..isNatural = shown.childAlignment != null;
      final given = trace.given = trace.isUnderWay || animation.ends != null
          ? _constraintsOnTheWay(trace, last, now, plan)
          : shown.forChild;
      if (isShown) {
        _asking(
            isAnew: last != null && _isSudden(last, trace),
            () => _show(child, given));
      } else {
        _addToMeasured();
        // The parent can also ask where a line of text is. This doesn't count
        // like the question itself. Otherwise, a box in this one could go on
        // from the wrong size.
        _because(_Reason.shown, () => _layOut(child, _told ?? given));
      }
      final BoxGeometry(:space, :box, :content, :anchor) = trace.geometry;
      final size = _seenSizeOf(child);
      final isExpected =
          (size - content.size as Offset).distance < BoxGeometry.visible;
      final seen = isExpected ? content : anchor.inscribe(size, content);
      trace
        ..overhang = EdgeInsets.fromLTRB(
            content.left - seen.left,
            content.top - seen.top,
            seen.right - content.right,
            seen.bottom - content.bottom)
        ..geometry = BoxGeometry(space, box, seen.topLeft & child.size, anchor);
    }

    size = constraints.constrain(trace.geometry.space);
    trace.contentGoesOn = _movement.goesOn;
    // How much larger it still gets, with what is in it.
    final rest = !trace.goesOn
        ? Offset.zero
        : constraints.constrain((goal == null
                    ? trace.base
                    : plan.place(trace.base.content.size + trace.rest))
                .space) -
            size as Offset;
    _passes.add(trace
      ..constraints = constraints
      ..reason = _reason
      ..number = number);
    _movement = others +
        _ownMovement(
            trace, last == null ? Offset.zero : _movementSince(last, trace),
            rest: rest);
    // The parent also has to ask again if it got an answer from the way, even
    // if that was in another frame.
    _isOnTheWay = _isAnyOnTheWay(_passes) ||
        _isAnyOnTheWay(_answers) ||
        _change == _Change.none && _isAnyOnTheWay(_lastAnswers);
    if (_isAnyBehind(_passes) || _isAnyBehind(_answers)) {
      _goOnWith([this], _contentInFrame);
    }
    _geometry = trace.geometry;
    _visibility = trace.visibility;
    _latest = trace;
    if (isShown) {
      final rest = goal == null ? _plan(animation.target, trace.room) : plan;
      _closes = rest.closes ||
          (goal == null ? rest.place(trace.base.content.size) : trace.base)
              .hasClosedBox;
      final before = _shown?.geometry;
      if (before != null && before.distanceTo(_geometry) > 0) didMove();
    }
    if (child != null) {
      (child.parentData! as BoxParentData).offset =
          _geometry.box.topLeft + _geometry.content.topLeft;
    }
  }

  static bool _isAnyOnTheWay(List<BoxTrace> traces) {
    for (final trace in traces) {
      if (trace.isOnTheWay) return true;
    }
    return false;
  }

  /// Whether something has suddenly changed on the way. The box gets used to
  /// that in any case, also if its animation stands still.
  bool get _hasSurprises =>
      _passes.any((pass) => pass.surprises.isNotEmpty) ||
      _answers.any((answer) => answer.surprises.isNotEmpty);

  /// Whether one of these [traces] isn't where it should be, although no style
  /// moves the box there.
  static bool _isAnyBehind(List<BoxTrace> traces) {
    for (final trace in traces) {
      if (trace.surprises.isNotEmpty || trace.isUnderWay && !trace.isOnTheWay) {
        return true;
      }
    }
    return false;
  }

  /// How large the [content] looks. A box that is on the way itself can be
  /// larger or smaller than this one has told it to be.
  Size _seenSizeOf(RenderBox content) {
    RenderBox? box = content;
    bool isTight = content.constraints.isTight;
    while (box is RenderProxyBox) {
      box = box.child;
      // A new box in there can still wait for its turn in this frame. It gets
      // the size that it is told.
      if (box != null && !box.hasSize) return content.size;
      isTight = isTight || box != null && box.constraints.isTight;
    }
    if (box is! RenderSmoothBox) return content.size;
    final size = box.geometry.space;
    if (isTight && box._isOnTheWay && !box.constraints.isSatisfiedBy(size)) {
      // The other box isn't as large as it has been told to be yet. Nobody
      // tells this one when that changes, because there is only one size.
      if (!_woken.contains(box)) _woken = [..._woken, box];
      _goOnWith([box]);
    }
    return size;
  }

  BoxTrace? _latest;

  /// Where the box would be if nothing moved it any more, and if there were no
  /// keyframes.
  Rect get restingPlace {
    final latest = _latest;
    if (latest == null) return Rect.zero;
    final BoxGeometry(:space, :box) =
        _plan(animation.target, latest.room).place(latest.base.content.size);
    // With another size, its parent can put it somewhere else, too.
    return box.translate(
        moveOfGrowingBox(this, space.width - size.width, Axis.horizontal),
        moveOfGrowingBox(this, space.height - size.height, Axis.vertical));
  }

  @override
  (double, double) fitGrowingChild(double growth, Axis axis) {
    final room = _latest?.room, content = child?.size;
    if (room == null || content == null) return (0, 0);
    final isWide = axis == Axis.horizontal;
    final plan = _plan(animation.target, room);
    (double, double) fit(Size content) {
      final BoxGeometry(:space, :box, content: place) = plan.place(content);
      return isWide
          ? (box.left + place.left, space.width)
          : (box.top + place.top, space.height);
    }

    final (start, length) = fit(content);
    final (nextStart, nextLength) = fit(isWide
        ? Size(content.width + growth, content.height)
        : Size(content.width, content.height + growth));
    return (nextStart - start, nextLength - length);
  }

  /// What the content is told while the box isn't where its style wants it to
  /// be yet. The plan [now] is the one for its style, and [plan] the one for
  /// the end of its way.
  BoxConstraints _constraintsOnTheWay(
      BoxTrace trace, BoxTrace? last, BoxPlan now, BoxPlan plan) {
    // All of the styles that it is between, or the one that it moves to.
    final plans = switch (animation.ends) {
      null => [trace.isDirect ? now : plan],
      final ends => _plansOf(ends, trace.rooms!),
    };
    trace.isNatural = plans.every((plan) => plan.childAlignment != null) &&
        (last == null || !trace.isUnderWay || last.isNatural);
    trace.hasNewContent = _hasStarted(last, trace)
        ? last!.hasNewContent
        : _change == _Change.contentIsNew;
    final (minWidth, maxWidth, alongWidth) =
        _lengthsOnTheWay(trace, last, plans, isWide: true);
    final (minHeight, maxHeight, alongHeight) =
        _lengthsOnTheWay(trace, last, plans, isWide: false);
    trace
      ..alongWidth = alongWidth
      ..alongHeight = alongHeight;
    return BoxConstraints(
        minWidth: minWidth,
        maxWidth: maxWidth,
        minHeight: minHeight,
        maxHeight: maxHeight);
  }

  /// Whether the box was already on the same way in the [last] frame.
  static bool _hasStarted(BoxTrace? last, BoxTrace trace) =>
      last != null && last.isUnderWay && last.motion == trace.motion;

  /// How wide or how high the content can be on the way.
  (double min, double max, ContentWay way) _lengthsOnTheWay(
      BoxTrace trace, BoxTrace? last, List<BoxPlan> plans,
      {required bool isWide}) {
    double of(Size size) => isWide ? size.width : size.height;
    double most(BoxConstraints constraints) =>
        isWide ? constraints.maxWidth : constraints.maxHeight;
    double least(BoxConstraints constraints) =>
        isWide ? constraints.minWidth : constraints.minHeight;

    double room = 0;
    bool closes = true, isTight = true;
    for (final BoxPlan(:forChild, :closesWidth, :closesHeight) in plans) {
      room = max(room, most(forChild));
      if (!(isWide ? closesWidth : closesHeight)) closes = false;
      if (least(forChild) < most(forChild)) isTight = false;
    }
    final inside = of(trace.inside);
    final shown = max(0.0, of(trace.geometry.content.size));
    final goal = of(trace.base.content.size);
    // The parent can also say how wide it is, and still only repeat what the
    // content needs.
    final isOwn = isWide
        ? trace.ownsWidth && plans.any((plan) => !plan.givesWidth)
        : trace.ownsHeight && plans.any((plan) => !plan.givesHeight);
    final hadLess = isWide ? trace.hadLessWidth : trace.hadLessHeight;
    // If a box in this one is still on its way, the content will have another
    // size in the end. But not if this box says how large it is.
    final isGiven = !isOwn && isTight;
    final end = isGiven
        ? goal
        : max(0.0, goal + (isWide ? trace.rest.dx : trace.rest.dy));

    final known = !_hasStarted(last, trace)
        ? null
        : isWide
            ? last!.alongWidth
            : last!.alongHeight;
    // If a box around this one suddenly tells it something else, content that
    // moves along with its box starts from where it is now.
    final started = _isAskedAnew && (known?.follows ?? false) ? null : known;
    bool follows = started?.follows ?? false;
    bool wasFull = started?.wasFull ?? false;
    // Nobody has seen how large the content of a closed box was.
    if (started == null && last != null && !last.geometry.hasClosedBox) {
      if (last.given case final before?) {
        final had = of(last.geometry.content.size), told = most(before);
        final all = last.isNatural ? max(told, of(last.inside)) : told;
        wasFull = had > all - BoxGeometry.visible;
        // If it was only told how much there will be in the end, it can also
        // have taken all of that, and still not fill the box.
        follows = wasFull || had > told - BoxGeometry.visible;
      }
    }
    // A box in this one can move on its own, and bounce. So this has to stay
    // what it was at first. And if the content only needs all of the space now,
    // there still has to be enough until it gets smaller.
    bool fills = started?.fills ??
        !isOwn && max(goal, end) >= room - BoxGeometry.visible;
    final hadRoom =
        (started?.hadRoom ?? false) || shown > end - BoxGeometry.visible;
    (double, double, ContentWay) between(double least, double most) => (
          // Both can be the same except for a rounding error. Then a menu in
          // there would still ask everything in it for its size.
          most - least < BoxGeometry.visible ? max(least, most) : least,
          max(least, most),
          (
            follows: follows,
            wasFull: wasFull,
            fills: fills,
            hadRoom: hadRoom,
          ),
        );

    // What a closing box contains stays as it was.
    if (closes) {
      final kept = plans.first.forChild;
      return between(least(kept), most(kept));
    }
    // If the box gives the size, the content moves along. If the size came from
    // the content before, it can need more than that. And if it already was as
    // large as it will be, a word doesn't break only because the box bounces.
    if (isGiven) {
      return between(shown, follows && !hadRoom ? shown : goal);
    }
    // Otherwise, the content is as large as it will be in the end. If it was
    // stretched, it still is. A word doesn't break only because the box is too
    // small for it at the moment. But if it had to break before, or if it takes
    // all the space that there is, it goes on like that. So it does if the
    // parent had given the box less space than it wanted.
    if (started == null && follows && !(fills || hadLess)) {
      follows = !trace.hasNewContent;
      if (isWide) {
        // A text that will have one line has it at once. Otherwise, its last
        // word would only come up when the box has got all of its width.
        follows = follows &&
            (isOwn || end <= shown + BoxGeometry.visible || _hasBox(child!));
      } else if (follows) {
        // This only makes a difference for what there is to see.
        final isShown = _reason == _Reason.shown;
        // If it needs to be higher than before, it is so at once. Then nothing
        // in it is too low for its own content on the way. But if it already
        // was, because the box had cut it off, there is more and more of it to
        // see.
        follows = hadRoom ||
            isShown &&
                _heightOf(child!, last!.given!, most: room) >
                    last.geometry.content.height + BoxGeometry.visible;
        // The children of a column can also share its height. With only as much
        // as they need together, one of them could still have too little. Then
        // it would only jump to its place in the end.
        follows = follows &&
            (!isShown ||
                _heightOf(child!, plans.last.forChild, most: end) >
                    end - BoxGeometry.visible);
      }
    }
    if (follows) {
      // It can be faster than the box. But then it doesn't get more space than
      // there is, unless it already had more.
      final largest = fills && wasFull
          ? min(shown, of(last!.geometry.content.size))
          : hadRoom
              ? max(shown, goal)
              : shown;
      final most = trace.isNatural && wasFull ? max(inside, largest) : largest;
      // But the children of a column can share its height. If one of them needs
      // less now, the others would only get the rest in the end, all at once.
      // So they get it as soon as everything has enough.
      final isEnough = started != null &&
          fills &&
          !isWide &&
          most < room &&
          most > max(goal, end) - BoxGeometry.visible;
      if (!isEnough) return between(trace.isNatural ? 0 : shown, most);
      fills = follows = false;
    }
    return trace.isNatural
        ? between(0, fills ? max(inside, room) : room)
        : between(shown, room);
  }

  /// Whether there is another box in this [content]. It has its own way, and
  /// would lose it if it was suddenly told something else.
  static bool _hasBox(RenderObject content) {
    if (content is RenderSmoothBox) return true;
    bool result = false;
    content.visitChildren((child) => result = result || _hasBox(child));
    return result;
  }

  /// How high the [content] would be in the end if it were as wide as [before],
  /// and could be up to [most] high.
  double _heightOf(RenderBox content, BoxConstraints before,
      {required double most}) {
    final constraints = BoxConstraints(
        minWidth: before.minWidth, maxWidth: before.maxWidth, maxHeight: most);
    for (final known in _sizes) {
      if (known.constraints == constraints) {
        return known.size.height + known.movement.rest.dy;
      }
    }
    // This is only a question in between. So whoever comes next still has to
    // lay it out like before.
    final told = _told;
    final (size, movement) = _because(
        _Reason.now, () => _countMovement(() => _layOut(content, constraints)));
    _told = told;
    return size.height + movement.rest.dy;
  }

  /// Whether the content is told something else now than in the [last] frame,
  /// and not only because everything has moved a bit.
  static bool _isSudden(BoxTrace last, BoxTrace trace) {
    final before = last.given, now = trace.given!;
    if (before == null) return false;
    if (last.motion != trace.motion || last.turns != trace.turns) return true;
    if (before == now) return false;
    final room = last.changeOfRoom(trace.room);
    final base = trace.base.changeFrom(last.base);
    final way = trace.geometry.changeFrom(last.geometry);
    // The parent can also stop to give back what the box asks for. Then the box
    // has another room and another base at once, but nothing has moved.
    double most(bool isSame, double room, double base, double way) =>
        max(way.abs(), isSame ? max(room, base.abs()) : 0.0);
    final x = most(last.ownsWidth == trace.ownsWidth, room.dx, base.dx, way.dx);
    final y =
        most(last.ownsHeight == trace.ownsHeight, room.dy, base.dy, way.dy);
    bool isFar(double a, double b, double way) =>
        a != b && !((a - b).abs() <= 1 + 2 * way);
    return isFar(before.minWidth, now.minWidth, x) ||
        isFar(before.maxWidth, now.maxWidth, x) ||
        isFar(before.minHeight, now.minHeight, y) ||
        isFar(before.maxHeight, now.maxHeight, y);
  }

  /// The answer of the last frame that is most like the one that this
  /// [question] needs now: it was given for a similar [reason], and for similar
  /// [constraints].
  BoxTrace? _findSimilarAnswer(_Question question, BoxConstraints constraints,
      {required int reason}) {
    // See [_countFrame].
    if (animation.isAppearing) return null;
    BoxTrace? best;
    int least = 0;
    double nearest = 0;
    for (final answer in _lastAnswers) {
      if (!question.isOf(answer)) continue;
      final difference = _differenceOf(reason, answer.reason);
      if (difference == null) continue;
      final isOutdated = answer.isOutdatedFor(constraints);
      if (best != null && best.isOutdatedFor(constraints) != isOutdated) {
        if (isOutdated) continue;
        best = null;
      }
      final distance =
          _distanceOf(constraints, answer.constraints, noEnd: double.infinity);
      if (best == null ||
          difference < least ||
          difference == least && distance <= nearest) {
        (best, least, nearest) = (answer, difference, distance);
      }
    }
    return best;
  }

  /// Answers a [question] of the parent before the box is laid out.
  ///
  /// The parent can ask the same one several times in a frame, with other
  /// [constraints] each time. If the box has just appeared, this also asks what
  /// the answer [wasBefore].
  BoxGeometry _answer(_Question question, BoxConstraints constraints,
      BoxTrace Function(BoxTrace? last, bool asksAnew) answer,
      {required BoxGeometry Function(Style style) wasBefore}) {
    _countFrame();
    _wasAsked = true;
    final others = _answersTo(question);
    final before =
        others.where((other) => other.constraints == constraints).firstOrNull;
    final number = before?.number ?? question.numberOf(others.length);
    final similar = _findSimilarAnswer(question, constraints, reason: _reason);
    final own = similar?.reason == _reason ? similar : null;
    final last = similar ??
        (question == _Question.layout ? _passes.lastOrNull ?? _shown : null) ??
        _start(wasBefore);
    final (trace, movement) = _countMovement(() {
      final trace = answer(last, own == null || _isAskedAnew)
        ..goOnAfter(last, contentGoesOn: _movement.goesOn)
        ..contentGoesOn = _movement.goesOn;
      _movement = _ownMovement(
          trace, own == null ? Offset.zero : _movementSince(own, trace),
          startsAnew: trace.startsAnew);
      return trace;
    });
    _movement += movement;
    _answers
      ..remove(before)
      ..add(trace
        ..constraints = constraints
        ..reason = _reason
        ..number = number);
    // The parent doesn't have to lay out the box after that.
    if (trace.isOnTheWay) _isOnTheWay = true;
    return trace.geometry;
  }

  /// These [constraints], but nothing in them has to be endless.
  ///
  /// To find out how high something is, Flutter can also ask that for an
  /// endless width. Nobody ever sees the box like that, but it can't be on the
  /// way to there or from there.
  static BoxConstraints _withEnd(BoxConstraints constraints) =>
      constraints.hasInfiniteWidth || constraints.hasInfiniteHeight
          ? constraints.copyWith(
              minWidth: constraints.hasInfiniteWidth ? 0 : null,
              minHeight: constraints.hasInfiniteHeight ? 0 : null)
          : constraints;

  BoxGeometry _dryLayout(BoxConstraints constraints) {
    final room = _withEnd(constraints);
    return _answer(
        _Question.layout,
        constraints,
        (last, asksAnew) =>
            _followLayout(last, room, asksAnew: asksAnew, isDry: true),
        wasBefore: (style) => _placeBefore(style, room, isDry: true));
  }

  @override
  @protected
  Size computeDryLayout(covariant BoxConstraints constraints) =>
      constraints.constrain(_dryLayout(constraints).space);

  @override
  double? computeDryBaseline(
          covariant BoxConstraints constraints, TextBaseline baseline) =>
      _baselineFor(constraints, baseline, () {
        final distance = child?.getDryBaseline(
            _plan(style, _withEnd(constraints)).forChild, baseline);
        if (distance == null) return null;
        final geometry = _dryLayout(constraints);
        return geometry.box.top + geometry.content.top + distance;
      });

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      _baselineFor(constraints, baseline,
          () => super.computeDistanceToActualBaseline(baseline));

  /// Where the box has said that its baselines are, before it was laid out or
  /// after that.
  ///
  /// Flutter also remembers that until the box has to be laid out again. But in
  /// debug mode, it checks that the box would still say the same. On the way,
  /// that can depend on the reason.
  final _baselines = <(BoxConstraints, TextBaseline), double?>{};

  double? _baselineFor(BoxConstraints constraints, TextBaseline baseline,
      double? Function() find) {
    _wasAsked = true;
    return _baselines.putIfAbsent((constraints, baseline), find);
  }

  /// Whether everything around the box gives it back what it asks for along
  /// this [axis], if there is enough space and if nothing else needs more.
  ///
  /// This is so for most of what an [IntrinsicWidth] can contain. But a table
  /// shares its spare space between its columns, and a ListTile with something
  /// at its end takes a bit from its title.
  bool _isGivenBack(Axis axis) {
    for (RenderObject? node = parent; node != null; node = node.parent) {
      switch (node) {
        case RenderIntrinsicWidth() when axis == Axis.horizontal:
        case RenderIntrinsicHeight() when axis == Axis.vertical:
          return true;
        case RenderProxyBox():
        case RenderShiftedBox():
        case RenderFlex():
        case RenderStack():
        case RenderListBody():
        case RenderAbstractViewport():
          break;
        default:
          return false;
      }
    }
    return false;
  }

  /// Where the next motion of an answer starts, if the parent has given the box
  /// something else along this [axis] than it had asked for with the [last]
  /// one or with the other one. Otherwise, everything around the box would jump
  /// as soon as the parent gives it what it wants.
  ///
  /// This isn't exactly what the box had, but a bit closer to what it wants,
  /// although nobody can see that. If the parent gives it that, the box knows
  /// at once that its size is up to itself again.
  ({double length, bool isLess})? _startOf(BoxTrace last, Axis axis) {
    // If a box around this one doesn't ask for the same reason any more, it
    // starts from what everybody has seen.
    final pass = _isAskedAnew || last.reason != _reason
        ? _shown
        : _find(_lastPasses, last.reason, 0);
    if (pass == null) return null;
    final asked = last.geometry.space.width;
    final (given, questions) = switch (axis) {
      Axis.horizontal => (
          pass.ownsWidth ? asked : pass.room.constrainWidth(asked),
          const [_Question.minWidth, _Question.maxWidth],
        ),
      Axis.vertical => (
          pass.ownsHeight ? asked : pass.room.constrainHeight(asked),
          const [_Question.minHeight, _Question.maxHeight],
        ),
    };
    for (final answer in _lastAnswers) {
      if (answer.reason == last.reason &&
          questions.any((question) => question.isOf(answer)) &&
          (answer.geometry.space.width - given).abs() < BoxGeometry.visible) {
        return null;
      }
    }
    if (!_isGivenBack(axis)) return null;
    final isLess = given < asked;
    return (
      length: given + (isLess ? 2 : -2) * BoxGeometry.visible,
      isLess: isLess
    );
  }

  /// What the content did when it was asked for its least width or height in
  /// this frame, for each reason.
  final _movementsFor =
      <(int reason, _Question question, _Movement movement)>[];

  /// The [movement] of the content for this [question].
  ///
  /// An [IntrinsicWidth] has only one width to choose from. So it asks what is
  /// in it for both of them at once, and remembers that. If its parent then
  /// asks for the other one, the boxes in there don't hear of it.
  _Movement _movementFor(_Question question, _Movement movement) {
    final least = switch (question) {
      _Question.maxWidth => _Question.minWidth,
      _Question.maxHeight => _Question.minHeight,
      _ => question,
    };
    for (final (index, known) in _movementsFor.indexed) {
      if (known.$1 != _reason || known.$2 != least) continue;
      if (question != least) {
        return identical(movement, _Movement.none) ? known.$3 : movement;
      }
      _movementsFor[index] = (_reason, least, movement);
      return movement;
    }
    if (question == least) _movementsFor.add((_reason, least, movement));
    return movement;
  }

  /// How wide or high the box wants to be, if [ofChild] tells that for its
  /// content.
  double _intrinsic(_Question question, Axis axis, double extent,
      double Function(RenderBox child, double extent) ofChild) {
    final child = this.child;
    final own =
        axis == Axis.horizontal ? _ownHeight(extent) : _ownWidth(extent);
    double lengthOf(
            RenderBox child, double extent, int kind, Questions questions) =>
        questions.sizeWith(BoxConstraints(maxHeight: extent), kind, () {
          final (length, movement) =
              _countMovement(() => ofChild(child, extent));
          _movement += _movementFor(question, movement);
          return Size(length, 0);
        }).width;
    BoxGeometry measure(Style style, int reason, Questions questions,
            [int? end]) =>
        _because(
            reason,
            () => BoxGeometry(
                Size(
                    BoxPlan.intrinsicSize(
                        style,
                        axis,
                        own?.lengthAt(end) ?? extent,
                        _textDirection,
                        (extent) => child == null
                            ? 0
                            : lengthOf(
                                child, extent, Look.kindOf(style), questions)),
                    0),
                Rect.zero,
                Rect.zero));
    List<BoxGeometry>? lengths;
    return _answer(question, BoxConstraints(maxWidth: extent),
            (last, asksAnew) {
      final starts = last != null && last.motion != animation.motion;
      final start = starts ? _startOf(last, axis) : last?.start;
      final trace = _follow(
        starts && start != null
            ? BoxTrace.first(
                BoxGeometry(Size(start.length, 0), Rect.zero, Rect.zero))
            : last,
        asksAnew: asksAnew,
        isGiven: false,
        measure: (style, questions) => measure(style, _Reason.goal, questions),
        measureNow: (reason, questions) {
          final ends = animation.ends;
          if (ends == null) return measure(style, reason, questions);
          final all = [
            for (final (index, end) in ends.indexed)
              measure(end.style, _reasonFor(end), questions, index),
          ];
          if (questions.areNew) lengths = all;
          return _mix(ends, all);
        },
      );
      final BoxTrace(:excess, :moment) = trace;
      // When a motion turns around, it first goes on for a moment. But if the
      // parent has only given the box more because of something else, the box
      // never asks for even more than that. In a dialog, this could be a lot.
      if ((start, excess)
          case ((isLess: false, length: _), (final more, :final at))
          when moment.left > at) {
        trace.geometry = trace.geometry.plus(more, 1 - moment.left / at);
      }
      // If something has given it a new way since then, that starts here.
      final isNew = start != null && excess?.at == moment.left;
      return trace
        ..lengths = lengths?.map((length) => length.space.width).toList()
        ..startsAnew = trace.startsAnew || starts && start != null
        ..start = isNew
            ? (length: trace.at(moment).space.width, isLess: start.isLess)
            : start;
    }, wasBefore: (style) => measure(style, _Reason.end, Questions()))
        .space
        .width;
  }

  @override
  double computeMinIntrinsicWidth(double height) => _intrinsic(
      _Question.minWidth,
      Axis.horizontal,
      height,
      (child, height) => child.getMinIntrinsicWidth(height));

  @override
  double computeMaxIntrinsicWidth(double height) => max(
      // While the box moves, both of them do that on their own.
      getMinIntrinsicWidth(height),
      _intrinsic(_Question.maxWidth, Axis.horizontal, height,
          (child, height) => child.getMaxIntrinsicWidth(height)));

  @override
  double computeMinIntrinsicHeight(double width) => _intrinsic(
      _Question.minHeight,
      Axis.vertical,
      width,
      (child, width) => child.getMinIntrinsicHeight(width));

  @override
  double computeMaxIntrinsicHeight(double width) => max(
      getMinIntrinsicHeight(width),
      _intrinsic(_Question.maxHeight, Axis.vertical, width,
          (child, width) => child.getMaxIntrinsicHeight(width)));
}

/// How large something is.
class _Measured {
  const _Measured(this.constraints, this.size, this.movement, this.before);
  final BoxConstraints constraints;
  final Size size;

  /// What the boxes in it did in this frame.
  final _Movement movement;

  /// How large it was in the last frame, for whoever has asked.
  final Size? before;
}

/// What can have happened to a box since the last frame. If it is more than one
/// of these, the last one counts.
enum _Change {
  none,

  /// The box itself moves.
  moves,

  /// A box in it goes on to where it was already going.
  contentMoves,

  /// A box in it starts to move, or to move to another place.
  contentStarts,

  /// Something else is in it.
  contentIsNew
}

/// What boxes did in a frame.
class _Movement {
  const _Movement(this.way,
      {required this.goesOn,
      this.rest = Offset.zero,
      this.startsAnew = false,
      this.box,
      this.first,
      this.second});

  static const none = _Movement(Offset.zero, goesOn: false);

  /// How much their width and their height have changed since the last frame.
  final Offset way;

  /// Whether one of them is still on the way. Then it can be somewhere else in
  /// the next frame, even if it doesn't tell its parent.
  final bool goesOn;

  /// How much wider and higher they still get until they are there. If there
  /// are several boxes, this is only about the one with the longest way.
  final Offset rest;

  /// See [BoxTrace.startsAnew].
  final bool startsAnew;

  /// The box that this is about, if it is on its own way, and the movements that
  /// are a part of this one.
  final RenderSmoothBox? box;
  final _Movement? first, second;

  /// This, if there is anything in it that isn't over yet.
  _Movement? get ifGoesOn => goesOn ? this : null;

  /// Whether everything that [goesOn] here stands still at the moment.
  bool get standsStill {
    // There can be thousands of them, so this isn't recursive.
    final parts = [if (goesOn) this];
    while (parts.isNotEmpty) {
      final _Movement(:box, :first, :second) = parts.removeLast();
      if (box != null && (!box.animation.standsStill || box._hasSurprises)) {
        return false;
      }
      if (first != null) parts.add(first);
      if (second != null) parts.add(second);
    }
    return true;
  }

  _Movement operator +(_Movement other) {
    if (identical(other, none)) return this;
    double farther(double a, double b) => a.abs() > b.abs() ? a : b;
    return _Movement(way + other.way,
        goesOn: goesOn || other.goesOn,
        rest: Offset(
            farther(rest.dx, other.rest.dx), farther(rest.dy, other.rest.dy)),
        startsAnew: startsAnew || other.startsAnew,
        first: ifGoesOn,
        second: other.ifGoesOn);
  }
}

/// Why a box lays out its content.
abstract final class _Reason {
  /// To show it like that. This is the last time in a frame.
  static const shown = 0;

  /// To find out where the box moves to.
  static const goal = 1;

  /// To find out where the box would be with its style right now.
  static const now = 2;

  /// To find out where it would be with one of several styles that it is
  /// between. The others have the next numbers.
  static const end = 3;

  /// If there are more styles than that, all others share the last number.
  static const count = 8;

  /// How many numbers there are for the reasons of 15 boxes in each other.
  static const most = 35184372088832;
}

/// What a parent can ask a box.
enum _Question {
  layout,
  minWidth,
  maxWidth,
  minHeight,
  maxHeight;

  /// The question that this is an [answer] to.
  static _Question of(BoxTrace answer) => values[answer.number % values.length];

  /// Whether this is an [answer] to this question.
  bool isOf(BoxTrace answer) => of(answer) == this;

  /// The [BoxTrace.number] of an answer to this question, if there are this
  /// many [others] in the same frame.
  int numberOf(int others) => index + others * values.length;
}
