import 'dart:math' show max, min;

import 'package:animated_styled_widget/src/box_geometry.dart';
import 'package:animated_styled_widget/src/box_trace.dart';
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
abstract class RenderSmoothBox extends RenderShiftedBox {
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
  int _motion = 0;

  /// Takes over what the [animation] says.
  @mustCallSuper
  void update() {
    final StyleAnimation(:look, :now, :goal, :motion) = animation;
    // It has to find out where it starts before anything moves.
    final starts = motion != _motion &&
        goal != null &&
        (!haveSameLayout(now, goal) || now.textStyle != goal.textStyle);
    if (starts || _isOnTheWay || !look.hasSameLayoutAs(_look)) _markMoved();
    if (animation.ends == null) _numbers.clear();
    _look = look;
    _motion = motion;
    _checkTime();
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
      });

  // What the box knows about its content.

  /// How large the content is with these constraints, as far as somebody had to
  /// know that in this frame or in the last one.
  var _sizes = <BoxConstraints, List<_Measured>>{},
      _lastSizes = <BoxConstraints, List<_Measured>>{};

  /// How large the content was in this frame and in the last one, for each
  /// reason to ask.
  var _sizesFor = <int, Size>{}, _lastSizesFor = <int, Size>{};

  /// Whether the content has changed since the last frame.
  bool _isContentNew = true, _hasNewContent = true;

  bool _hasOnlyMoved = false;
  void _markMoved() {
    _hasOnlyMoved = true;
    markNeedsLayout();
    _hasOnlyMoved = false;
  }

  /// This is also called by the content each time that it can have another
  /// size.
  @override
  void markNeedsLayout() {
    if (!_hasOnlyMoved && !_isShowing) {
      _hasNewContent = true;
      _forgetSizes();
    }
    super.markNeedsLayout();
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
  /// this one, with the reason for it, and how often that was the reason
  /// before.
  ///
  /// Some parents lay out a box more than once, with other constraints each
  /// time. One of them is a [RenderSmoothBox] that is on the way itself.
  ///
  /// Those of a box at rest stay here until something in it changes.
  final _lastPasses = <(int, int), BoxTrace>{},
      _passes = <(int, int), BoxTrace>{};

  /// The same for the other questions that a parent can ask.
  final _lastAnswers = <(int, _Question), BoxTrace>{},
      _answers = <(int, _Question), BoxTrace>{};

  bool _isCounting = false;

  /// Notices when this frame is over.
  void _countFrame() {
    _checkTime();
    if (_isCounting) return;
    _isCounting = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _isCounting = false;
      // What it has said before stays true for as long as neither the box nor
      // its content moves. Its parent doesn't have to ask again then.
      final isContentNew = _passes.isEmpty ? _hasNewContent : _isContentNew;
      bool isOver(Object _, BoxTrace trace) =>
          isContentNew ||
          trace.goesOn ||
          trace.moment.left != 0 ||
          trace.motion != animation.motion;
      if (_passes.isNotEmpty) {
        _shown = _passes.values.last;
        _lastPasses
          ..removeWhere(isOver)
          ..addAll(_passes);
        _passes.clear();
        _lastSizes = _sizes;
        _sizes = {};
        _lastSizesFor = _sizesFor;
        _sizesFor = {};
      }
      _lastAnswers
        ..removeWhere(isOver)
        ..addAll(_answers);
      _answers.clear();
    });
  }

  /// What the last frame has shown.
  BoxTrace? _shown;

  /// The one of these [answers] that was given for this [reason], or for the
  /// one that is most like it.
  ///
  /// If a box around this one is where it moved to, it asks the same as before,
  /// but for another reason. Then this box goes on from what it said before.
  static T? _answerFor<T>(int reason, Iterable<(int, T)> answers) {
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

  /// How different two reasons are, or null if they have nothing to do with each
  /// other. It counts more why the boxes around this one are laid out.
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
  BoxPlan _plan(Style style, BoxConstraints room, {BoxPlan? open}) =>
      BoxPlan(style, room,
          hasChild: child != null,
          textDirection: _textDirection,
          kept: open == null ? _shown?.given : open.forChild);

  /// The boxes that have only told how large they are.
  ///
  /// A box that is on the way asks its content for the size that it will have
  /// in the end, and shows it like it is now after that. If the boxes in it did
  /// the same each time, the work would double with every one of them.
  static final _measured = <RenderSmoothBox>[];

  /// Whether these boxes are about to be laid out again, to be shown.
  static bool _isShowing = false;

  /// Lays out the content like it is now. Nothing comes after that in this
  /// frame.
  void _show(RenderBox child, BoxConstraints constraints) {
    if (_measured.isNotEmpty) {
      // They could have the same constraints again. Then nobody would come back
      // to them.
      final boxes = [..._measured];
      _measured.clear();
      _isShowing = true;
      invokeLayoutCallback<BoxConstraints>((_) {
        for (final box in boxes) {
          if (box.attached) box.markNeedsLayout();
        }
      });
      _isShowing = false;
    }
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
      return _because(reason, () => child.getDryLayout(constraints));
    }
    if (reason == _Reason.shown) {
      return _because(reason, () => _layOut(child, constraints));
    }
    final path = _within(reason);
    final before = _lastSizesFor[path] ??
        _answerFor(path,
            _lastSizesFor.entries.map((entry) => (entry.key, entry.value)));
    var measured = _known(constraints, path, before);
    if (measured == null) {
      final (size, movement) = _because(
          reason, () => _countMovement(() => _layOut(child, constraints)));
      measured = _Measured(size, movement, path, before);
      (_sizes[constraints] ??= []).add(measured);
    }
    _movement += measured.movement;
    return _sizesFor[path] = measured.size;
  }

  /// How large the content is with these [constraints], if that is clear
  /// without laying it out again.
  ///
  /// A box in it can have different answers for the same question while it
  /// moves, because it didn't always start from the same place. So this is only
  /// the same question if it had the same answer in the last frame. But with too
  /// many of them, the work would grow with every box around it.
  _Measured? _known(BoxConstraints constraints, int reason, Size? before) {
    double differenceFrom(Size? other) => before == null || other == null
        ? 0
        : (other - before as Offset).distance;
    final known = _sizes[constraints];
    if (known != null) {
      _Measured best = known.first;
      for (final measured in known) {
        if (measured.reason == reason) return measured;
        if (differenceFrom(measured.before) < differenceFrom(best.before)) {
          best = measured;
        }
      }
      return known.length == 3 ||
              differenceFrom(best.before) < BoxGeometry.visible
          ? best
          : null;
    }
    Size? size;
    for (final last in _lastSizes[constraints] ?? const <_Measured>[]) {
      // Nothing in it has moved since then.
      if (!last.movement.goesOn &&
          differenceFrom(last.size) < BoxGeometry.visible) {
        size = last.size;
      }
    }
    size ??= _expectedSize(constraints);
    if (size == null) return null;
    final measured = _Measured(size, _Movement.none, reason, before);
    _sizes[constraints] = [measured];
    return measured;
  }

  /// What the boxes did that were laid out last, if they aren't in each other.
  static _Movement _movement = _Movement.none;

  /// How much the width and the height of this box have changed since the
  /// [last] trace, without anything that has suddenly changed.
  Offset _movementSince(BoxTrace last, BoxTrace trace) {
    final change = trace.geometry.space - last.geometry.space as Offset;
    final way = Offset(change.dx.abs(), change.dy.abs());
    final isOnItsWay = animation.moment.left != 0 ||
        animation.goal == null ||
        trace.surprises.isNotEmpty;
    if (isOnItsWay) return way;
    // At rest, it only does what everything in it and around it does.
    final most = _movement.way + last.changeOfRoom(trace.room);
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
    final last = _isContentNew ? null : _shown, given = last?.given;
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
  /// answer to another question, the box [asksAnew].
  ///
  /// This also counts the [_movement] of the content.
  BoxTrace _follow(
    BoxTrace? last, {
    required bool asksAnew,
    required bool isGiven,
    BoxConstraints room = const BoxConstraints(),
    required BoxGeometry Function(Style style, Questions questions) measure,
    required BoxGeometry Function(int reason, Questions questions) measureNow,
  }) {
    final StyleAnimation(:look, :goal, :moment, :letter, :fonts) = animation;
    final isSameMotion = last?.motion == animation.motion;
    final isAnew = asksAnew || !isSameMotion || last?.turns != animation.turns;

    Questions questions = Questions();
    bool hasAsked = false;
    BoxGeometry whereWith(Style style) {
      hasAsked = true;
      return _asking(
          isAnew: isAnew, () => measure(style, questions = Questions()));
    }

    BoxGeometry whereNow(int reason) {
      hasAsked = reason != _Reason.shown;
      return _asking(
          isAnew: isAnew, () => measureNow(reason, questions = Questions()));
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
          surprises: [
            for (final surprise in surprises)
              if (!surprise.excess.isNothing && surprise.left(_time) > 0)
                surprise,
          ],
          time: _time)
        ..answers = questions.answers
        ..hasAsked = hasAsked
        ..look = look
        ..isByKeyframes = goal == null;

      // Without a motion, the box is there at once.
      final before = last == null || moment.left == 0 && !isSameMotion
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
          movement: _movement.way + last.changeOfRoom(room),
          isSudden: fonts != last.fonts);
      return (pace, next == null ? null : last.at(moment, base: next));
    }

    if (moment.left == 0) {
      final base = whereNow(reason);
      // A line of text can also break when the letters are as large as they
      // get.
      final (pace, expected) = last.jolts == animation.jolts
          ? goAlongTo(base)
          : (Offset.zero, last.base);
      return trace(base, pace: pace, expected: isSameMotion ? expected : null);
    }
    // If keyframes have said where the box is, and still do, it is already
    // there. A new motion of its style is only one more thing that they are
    // laid over.
    final goesOn = isSameMotion ||
        goal == null &&
            last.isDirect &&
            !last.isOnTheWay &&
            animation.isWayClear;
    if (goesOn && last.turns == animation.turns && !asksAnew) {
      final base =
          last.isDirect || goal == null ? whereNow(reason) : whereWith(goal);
      final (pace, expected) = goAlongTo(base);
      return trace(base,
          isDirect: last.isDirect,
          pace: pace,
          excess: last.excess,
          speed: last.speed,
          share: last.share,
          expected: expected);
    }

    // If keyframes have suddenly taken over a part of the size, that part was
    // still up to the box before.
    var (start, speed) = isSameMotion
        ? (last.at(moment.withShare(last.moment.share)), null)
        : _startAfter(last);

    BoxGeometry? base;
    if (goal == null) {
      base = whereNow(_Reason.now);
    } else if (isGiven) {
      // If everything between both styles is a number, the style says it all.
      final now = whereNow(_Reason.now);
      if (start.distanceTo(now) < BoxGeometry.visible) return trace(now);
    }
    final isDirect = base != null;
    base ??= whereWith(goal!);
    if (isSameMotion &&
        last.turns == animation.turns &&
        !last.isDirect &&
        last.base.distanceTo(base) < BoxGeometry.visible) {
      // The answer is still the same one.
      return trace(base,
          isDirect: false,
          excess: last.excess,
          speed: last.speed,
          share: last.share);
    }

    // Nobody has seen the content of an empty box. So it can be as large as it
    // will be from the start.
    final BoxGeometry(:space, :box, :content) = start;
    if (child != null && (box.isEmpty || content.isEmpty)) {
      final place =
          _plan(goal ?? style, room).placeContent(base.content.size, box.size);
      start = BoxGeometry(space, box, place, base.anchor);
    } else {
      // The content goes on from where it was, and as large as it was. If it
      // gets another size now, one point of it still stays there. In a box that
      // stretches it, that is the corner where it starts.
      final plan = goal == null ? null : _plan(goal, room);
      final isStretched = plan != null && plan.childAlignment == null;
      start = BoxGeometry(space, box, last.overhang.inflateRect(content),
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
  /// enough.
  BoxTrace? _ownAnswer(
      double length, _Question a, _Question b, bool didBefore) {
    if (!length.isFinite) return null;
    for (final question in [a, b]) {
      final answer = _answers[(_reason, question)];
      if (answer == null || !answer.isOnTheWay && !didBefore) continue;
      final asked = answer.geometry.space.width;
      if ((length - asked).abs() < BoxGeometry.visible ||
          answer.surprises.isNotEmpty &&
              length > asked &&
              length < answer.base.space.width) {
        return answer;
      }
    }
    return null;
  }

  BoxTrace? _ownWidth(double width, {bool didBefore = false}) =>
      _ownAnswer(width, _Question.minWidth, _Question.maxWidth, didBefore);
  BoxTrace? _ownHeight(double height, {bool didBefore = false}) =>
      _ownAnswer(height, _Question.minHeight, _Question.maxHeight, didBefore);

  /// What the parent will give back if the box is where it moves to, or at one
  /// [end] of the styles that it is between.
  static double _lengthOf(BoxTrace answer, int? end) =>
      (end == null ? null : answer.lengths?.elementAtOrNull(end)) ??
      answer.base.space.width;

  /// These [constraints], but with what the box itself wants to have there, if
  /// it has a [width] or a [height] of its own.
  static BoxConstraints _roomWith(BoxConstraints constraints,
          {required double? width, required double? height}) =>
      BoxConstraints(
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
    final isOnTheWay = last != null && last.isOnTheWay;
    final ownWidth = _ownWidth(constraints.maxWidth,
        didBefore: isOnTheWay && last.ownsWidth);
    final ownHeight = _ownHeight(constraints.maxHeight,
        didBefore: isOnTheWay && last.ownsHeight);
    final ownsWidth = ownWidth != null, ownsHeight = ownHeight != null;
    BoxConstraints roomAt(int? end) => _roomWith(constraints,
        width: ownWidth == null ? null : _lengthOf(ownWidth, end),
        height: ownHeight == null ? null : _lengthOf(ownHeight, end));
    final room = roomAt(null), ends = animation.ends;
    final rooms =
        ends == null ? null : [for (int i = 0; i < ends.length; i++) roomAt(i)];
    final plan = _plan(style, room);
    if (last != null) {
      asksAnew = (asksAnew ||
              last.ownsWidth != ownsWidth ||
              last.ownsHeight != ownsHeight) &&
          !_wasAlreadyIn(room, last);
    }
    return _follow(
      last,
      asksAnew: asksAnew,
      isGiven: ends == null && plan.isGiven,
      room: room,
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
      ..ownsHeight = ownsHeight;
  }

  @override
  void performLayout() {
    _countFrame();
    final others = _movement;
    _movement = _Movement.none;
    final child = this.child, constraints = this.constraints;
    if (_passes.isEmpty) {
      _isContentNew = _hasNewContent;
      _hasNewContent = false;
    }

    int index = 0;
    while (_passes.containsKey((_reason, index))) {
      index++;
    }
    final own = _lastPasses[(_reason, index)];
    // Otherwise it starts from what it said for a similar reason, or from what
    // was shown.
    BoxTrace? last = own ??
        _answerFor(_reason, [
          for (final MapEntry(key: (reason, which), :value)
              in _lastPasses.entries)
            if (which == index) (reason, value),
        ]) ??
        _shown;
    if (last == null) {
      if (animation.beforeFirst case final before?) {
        final plan = _plan(before, constraints,
            open: _plan(animation.goal ?? style, constraints));
        last = BoxTrace.first(
            plan.place(_sizeOfContent(plan, _Reason.end, isDry: false)));
      }
    }

    _atEnds = null;
    final trace =
        _followLayout(last, constraints, asksAnew: own == null || _isAskedAnew);
    trace.fitInto(constraints);
    final goal = animation.goal, now = _plan(style, trace.room);
    final plan = goal == null ? now : _plan(goal, trace.room);
    trace.fade(last, _atEnds ?? [(plan, trace.base.box.size)]);
    final isShown = _reason == _Reason.shown;
    trace.goOnAfter(last, contentGoesOn: _movement.goesOn);
    if (child != null) {
      trace.isNatural = now.childAlignment != null;
      final given = trace.given = trace.isUnderWay || animation.ends != null
          ? _constraintsOnTheWay(trace, last)
          : now.forChild;
      if (isShown) {
        _asking(
            isAnew: last != null && _isSudden(last, trace),
            () => _show(child, given));
      } else {
        _measured.add(this);
        // The parent can also ask where a line of text is.
        _layOut(child, _told ?? given);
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

    _passes[(_reason, index)] = trace..contentGoesOn = _movement.goesOn;
    _movement = others +
        _Movement(last == null ? Offset.zero : _movementSince(last, trace),
            goesOn: trace.goesOn);
    // The parent also has to ask again if it got an answer from the way.
    final traces = [..._passes.values, ..._answers.values];
    _isOnTheWay = traces.any((trace) => trace.isOnTheWay);
    if (traces.any((trace) =>
        trace.surprises.isNotEmpty || trace.isUnderWay && !trace.isOnTheWay)) {
      _goOn();
    }
    _geometry = trace.geometry;
    _visibility = trace.visibility;
    _latest = trace;
    if (isShown) {
      final rest = goal == null ? _plan(animation.target, trace.room) : plan;
      _closes = rest.closes ||
          (goal == null ? rest.place(trace.base.content.size) : trace.base)
              .hasClosedBox;
    }
    size = constraints.constrain(_geometry.space);
    if (child != null) {
      (child.parentData! as BoxParentData).offset =
          _geometry.box.topLeft + _geometry.content.topLeft;
    }
  }

  /// How large the [content] looks. A box that is on the way itself can be
  /// larger or smaller than this one has told it to be.
  static Size _seenSizeOf(RenderBox content) {
    RenderBox? box = content;
    while (box is RenderProxyBox) {
      box = box.child;
    }
    return box is RenderSmoothBox ? box.geometry.space : content.size;
  }

  BoxTrace? _latest;

  /// Where the box would be if nothing moved it any more, and if there were no
  /// keyframes.
  Rect get restingPlace {
    final latest = _latest;
    return latest == null
        ? Rect.zero
        : _plan(animation.target, latest.room)
            .place(latest.base.content.size)
            .box;
  }

  /// What the content is told while the box isn't where its style wants it to
  /// be yet.
  BoxConstraints _constraintsOnTheWay(BoxTrace trace, BoxTrace? last) {
    final room = trace.room;
    // The style that it moves to, or all of the styles that it is between.
    final plans = switch (animation.ends) {
      null => [_plan(trace.isDirect ? style : animation.goal!, room)],
      final ends => _plansOf(ends, trace.rooms!),
    };
    trace.isNatural = plans.every((plan) => plan.childAlignment != null) &&
        (last == null || !trace.isUnderWay || last.isNatural);
    // How much space there is in the box at the moment.
    final inside =
        _plan(style, room).padding.deflateSize(trace.geometry.box.size);
    final hasStarted =
        last != null && last.isUnderWay && last.motion == trace.motion;
    trace.hasNewContent = hasStarted ? last.hasNewContent : _isContentNew;
    // Nobody has seen how large the content of a closed box was.
    final before =
        last == null || last.geometry.hasClosedBox ? null : last.given;

    (double min, double max, ContentWay way) along(Axis axis) {
      final isWide = axis == Axis.horizontal;
      double of(Size size) => isWide ? size.width : size.height;
      BoxConstraints way(BoxConstraints constraints) =>
          isWide ? constraints : constraints.flipped;
      final given = [for (final plan in plans) way(plan.forChild)];
      final shown = max(0.0, of(trace.geometry.content.size));
      final goal = of(trace.base.content.size);
      final room = given.map((constraints) => constraints.maxWidth).reduce(max);
      // The parent can also say how wide it is, and still only repeat what the
      // content needs.
      final isOwn = isWide ? trace.ownsWidth : trace.ownsHeight;

      final started =
          hasStarted ? (isWide ? last.alongWidth : last.alongHeight) : null;
      final follows = started?.follows ??
          before != null &&
              of(last!.geometry.content.size) >=
                  way(before).maxWidth - BoxGeometry.visible;
      // A box in this one can move on its own, and bounce. So this has to stay
      // what it was at first.
      final fills =
          started?.fills ?? !isOwn && goal >= room - BoxGeometry.visible;
      final hadRoom =
          (started?.hadRoom ?? false) || shown > goal - BoxGeometry.visible;
      (double, double, ContentWay) between(double min, double most) => (
            min,
            max(min, most),
            (follows: follows, fills: fills, hadRoom: hadRoom),
          );

      // What a closing box contains stays as it was.
      final closes =
          plans.every((plan) => isWide ? plan.closesWidth : plan.closesHeight);
      if (closes) return between(given.first.minWidth, given.first.maxWidth);
      // If the box gives the size, the content moves along. If the size came
      // from the content before, it can need more than that. And if it already
      // was as large as it will be, a word doesn't break only because the box
      // bounces.
      if (!isOwn && given.every((constraints) => constraints.hasTightWidth)) {
        return between(shown, follows && !hadRoom ? shown : goal);
      }
      // Otherwise, the content is as large as it will be in the end. If it was
      // stretched, it still is. A word doesn't break only because the box is
      // too small for it at the moment. But if it had to break before, or if it
      // takes all the space that there is, it goes on like that.
      if (follows && (fills || isWide && !trace.hasNewContent)) {
        final most = hadRoom && !fills ? max(shown, goal) : shown;
        return trace.isNatural
            ? between(0, max(of(inside), most))
            : between(shown, most);
      }
      return trace.isNatural
          ? between(0, fills ? max(of(inside), room) : room)
          : between(shown, room);
    }

    final (minWidth, maxWidth, alongWidth) = along(Axis.horizontal);
    final (minHeight, maxHeight, alongHeight) = along(Axis.vertical);
    trace
      ..alongWidth = alongWidth
      ..alongHeight = alongHeight;
    return BoxConstraints(
        minWidth: minWidth,
        maxWidth: maxWidth,
        minHeight: minHeight,
        maxHeight: maxHeight);
  }

  /// Whether the content is told something else now than in the [last] frame,
  /// and not only because everything has moved a bit.
  static bool _isSudden(BoxTrace last, BoxTrace trace) {
    final before = last.given, now = trace.given!;
    if (before == null) return false;
    if (last.motion != trace.motion || last.turns != trace.turns) return true;
    final room = last.changeOfRoom(trace.room);
    bool along(double Function(Offset offset) of, double min, double max,
        double nextMin, double nextMax) {
      final most = 1 +
          2 *
              [
                of(room),
                of(trace.base.changeFrom(last.base)).abs(),
                of(trace.geometry.changeFrom(last.geometry)).abs(),
              ].reduce((a, b) => a > b ? a : b);
      bool isFar(double a, double b) => a != b && !((a - b).abs() <= most);
      return isFar(min, nextMin) || isFar(max, nextMax);
    }

    return along((offset) => offset.dx, before.minWidth, before.maxWidth,
            now.minWidth, now.maxWidth) ||
        along((offset) => offset.dy, before.minHeight, before.maxHeight,
            now.minHeight, now.maxHeight);
  }

  /// Answers a [question] of the parent before the box is laid out.
  BoxGeometry _answer(_Question question,
      BoxTrace Function(BoxTrace? last, bool asksAnew) answer) {
    _countFrame();
    final key = (_reason, question);
    final own = _lastAnswers[key];
    final last = own ??
        _answerFor(_reason, [
          for (final MapEntry(key: (reason, asked), :value)
              in _lastAnswers.entries)
            if (asked == question) (reason, value),
        ]) ??
        (question == _Question.layout
            ? _passes.values.lastOrNull ?? _shown
            : null);
    final (trace, movement) = _countMovement(() {
      final trace = answer(last, own == null || _isAskedAnew)
        ..goOnAfter(last, contentGoesOn: _movement.goesOn)
        ..contentGoesOn = _movement.goesOn;
      _movement = _Movement(
          own == null ? Offset.zero : _movementSince(own, trace),
          goesOn: trace.goesOn);
      return trace;
    });
    _movement += movement;
    return (_answers[key] = trace).geometry;
  }

  BoxGeometry _dryLayout(BoxConstraints constraints) => _answer(
      _Question.layout,
      (last, asksAnew) =>
          _followLayout(last, constraints, asksAnew: asksAnew, isDry: true));

  @override
  @protected
  Size computeDryLayout(covariant BoxConstraints constraints) =>
      constraints.constrain(_dryLayout(constraints).space);

  @override
  double? computeDryBaseline(
      covariant BoxConstraints constraints, TextBaseline baseline) {
    final distance =
        child?.getDryBaseline(_plan(style, constraints).forChild, baseline);
    if (distance == null) return null;
    final geometry = _dryLayout(constraints);
    return geometry.box.top + geometry.content.top + distance;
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
        questions
            .sizeWith(BoxConstraints(maxHeight: extent), kind,
                () => Size(ofChild(child, extent), 0))
            .width;
    BoxGeometry measure(Style style, int reason, Questions questions,
            [int? end]) =>
        _because(
            reason,
            () => BoxGeometry(
                Size(
                    BoxPlan.intrinsicSize(
                        style,
                        axis,
                        own == null ? extent : _lengthOf(own, end),
                        _textDirection,
                        (extent) => child == null
                            ? 0
                            : lengthOf(
                                child, extent, Look.kindOf(style), questions)),
                    0),
                Rect.zero,
                Rect.zero));
    List<BoxGeometry>? lengths;
    return _answer(
      question,
      (last, asksAnew) => _follow(
        last,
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
      )..lengths = lengths?.map((length) => length.space.width).toList(),
    ).space.width;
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
  const _Measured(this.size, this.movement, this.reason, this.before);
  final Size size;

  /// What the boxes in it did in this frame.
  final _Movement movement;

  /// Why somebody has asked, and the answer in the last frame.
  final int reason;
  final Size? before;
}

/// What boxes did in a frame.
class _Movement {
  const _Movement(this.way, {required this.goesOn});

  static const none = _Movement(Offset.zero, goesOn: false);

  /// How much their width and their height have changed since the last frame.
  final Offset way;

  /// Whether one of them is still on the way. Then it can be somewhere else in
  /// the next frame, even if it doesn't tell its parent.
  final bool goesOn;

  _Movement operator +(_Movement other) =>
      _Movement(way + other.way, goesOn: goesOn || other.goesOn);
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
enum _Question { layout, minWidth, maxWidth, minHeight, maxHeight }
