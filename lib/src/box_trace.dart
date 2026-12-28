import 'dart:math' show max, min;

import 'package:animated_styled_widget/src/box_geometry.dart';
import 'package:animated_styled_widget/src/look.dart';
import 'package:animated_styled_widget/src/style.dart';
import 'package:animated_styled_widget/src/style_animation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

/// Where a box was in a frame, and how it got there.
///
/// It is always at its [base], which a style and the content say, plus what it
/// still has too much of on the way there.
class BoxTrace {
  /// Creates the trace of a frame of the motion with this number. The [time] is
  /// in seconds.
  BoxTrace(
    this.base, {
    required this.motion,
    required this.turns,
    this.jolts = 0,
    this.fonts = 0,
    this.cuts = 0,
    required this.moment,
    this.letter = Size.zero,
    this.isDirect = true,
    this.pace = Offset.zero,
    this.excess,
    this.speed,
    this.share = const Size(1, 1),
    this.surprises = const [],
    double time = 0,
  }) : geometry = _at(moment, base, excess, speed, share, surprises, time);

  /// Where a box comes from that nobody has seen before.
  BoxTrace.first(BoxGeometry geometry)
      : this(geometry, motion: -1, turns: 0, moment: Moment.end);
  bool get isFirst => motion < 0;

  static BoxGeometry _at(Moment moment, BoxGeometry base, Excess? excess,
      BoxGeometry? speed, Size share,
      [List<Surprise> surprises = const [], double time = 0]) {
    if (excess == null && speed == null && surprises.isEmpty) return base;
    // If keyframes take over a part of the size, that part is not there any
    // more.
    double part(double now, double before) => now < before ? now / before : 1;
    final x = part(moment.share.width, share.width);
    final y = part(moment.share.height, share.height);
    BoxGeometry left(BoxGeometry excess) =>
        x == 1 && y == 1 ? excess : excess.withPartOfSize(x, y);
    // On its own, one of them could be too much for the size of the box. So
    // this is about all of them together.
    BoxGeometry sum = BoxGeometry.none;
    if (excess case (final excess, :final at)) {
      sum = BoxGeometry.sum(sum, 1, left(excess), moment.left / at);
    }
    if (speed != null) sum = BoxGeometry.sum(sum, 1, left(speed), moment.push);
    return base.plus(_after(surprises, time, sum), 1);
  }

  /// This [sum] with what is left of the [surprises] at this [time].
  static BoxGeometry _after(
      List<Surprise> surprises, double time, BoxGeometry sum) {
    for (final surprise in surprises) {
      sum = BoxGeometry.sum(sum, 1, surprise.excess, surprise.left(time));
    }
    return sum;
  }

  /// Why the box was laid out, and how often that was the reason before in the
  /// same frame. If this is an answer to the parent, it says to which question,
  /// and how many answers to that one came before.
  int reason = 0, number = 0;

  /// What the box was told then.
  BoxConstraints constraints = const BoxConstraints();

  /// Whether a question in the next frame has gone on from it. Then it was only
  /// a question, too, if there is another one with the same [reason].
  bool wasOnlyAsked = false;

  /// Whether the box has been laid out in other frames since then, but not for
  /// this [reason].
  bool isOld = false;

  /// Whether this doesn't say any more where the box is with these [next]
  /// constraints.
  bool isOutdatedFor(BoxConstraints next) => isOld && next != constraints;

  /// Where the box is.
  BoxGeometry geometry;

  /// Where it would be without any way to go.
  final BoxGeometry base;

  /// How fast the content takes the box along with it, in pixels for each
  /// frame. This is only about what its letters don't do.
  final Offset pace;

  /// What a [StyleAnimation] said in this frame.
  final int motion, turns, jolts, fonts, cuts;
  final Moment moment;
  final Size letter;

  /// Whether the [base] is the place that the style gives to the box at each
  /// moment. Otherwise it is the one that it has in the end.
  bool isDirect;

  /// What the box had too much of when it started to move. It loses it on its
  /// way, with everything else that moves.
  final Excess? excess;

  /// How fast the box already was when it started to move, in a second.
  final BoxGeometry? speed;

  /// The [Moment.share] at that time.
  final Size share;

  /// What has suddenly changed on the way. The box still has to get used to it.
  final List<Surprise> surprises;

  bool get isOnTheWay =>
      excess != null || speed != null || surprises.isNotEmpty;

  /// Whether a box in this one was on the way. Then this box can also be
  /// somewhere else in the next frame.
  bool contentGoesOn = false;
  bool get goesOn => isOnTheWay || contentGoesOn;

  /// Whether the box has asked its content where it is now, or where it will
  /// be, and not only shown it.
  bool hasAsked = false;

  /// Whether the box is on the way, or already there while its content still
  /// moves.
  ///
  /// The content can be somewhere else than where the box expects it. So the
  /// box goes on like this until both are there. It also does as long as it has
  /// to [fitInto] what it has asked for on the way.
  bool isUnderWay = false;

  /// Finds out whether the box [isUnderWay] after the [last] trace.
  void goOnAfter(BoxTrace? last, {required bool contentGoesOn}) =>
      isUnderWay = isOnTheWay ||
          fit != null ||
          hasAsked && (contentGoesOn || last != null && last.contentGoesOn);

  /// Where the box is at another [moment] of the same motion, if it has this
  /// [base] then, and if there were no [surprises].
  BoxGeometry at(Moment moment, {BoxGeometry? base}) =>
      _at(moment, base ?? this.base, excess, speed, share);

  /// What is left of the [surprises] at this [time].
  BoxGeometry surprisesAt(double time) =>
      _after(surprises, time, BoxGeometry.none);

  /// How fast that is.
  BoxGeometry speedAt(Moment moment) {
    BoxGeometry sum = BoxGeometry.none;
    if (excess case (final excess, :final at)) {
      sum = BoxGeometry.sum(sum, 1, excess, moment.leftSpeed / at);
    }
    return switch (speed) {
      null => sum,
      final speed => BoxGeometry.sum(sum, 1, speed, moment.pushSpeed),
    };
  }

  /// Lets the box go along with its content, if that has made the [next] base
  /// out of the one that was [expected].
  ///
  /// The result is the new [pace], and where the box is based. That is null if
  /// it is the [next] one. Otherwise, some of the change comes as a surprise,
  /// like a line of text that breaks.
  ///
  /// The content can also take the box along with it. But then the box only
  /// gets faster bit by bit. If there are boxes in it that have a [movement],
  /// it can be as fast as they are, because they never jump either. If there
  /// are other letters all of a sudden, everything that they change is a
  /// surprise.
  (Offset, BoxGeometry?) follow(BoxGeometry next, BoxGeometry expected,
      {required Offset movement, required bool isSudden}) {
    // How much of a change is there at once, and the pace of that.
    (double, double) goAlong(double change, double pace, double movement) {
      if (isSudden) return (0, 0);
      final double most = 2 * max(max(0, change.sign * pace), movement);
      // Each line of text is a whole number of pixels high. So larger letters
      // make a box with some of them higher step by step.
      return change.abs() <= max(1, most)
          ? (change, change)
          : (change.sign * most, change.sign * max(1, most));
    }

    final Offset(dx: wider, dy: higher) = next.changeFrom(expected);
    final (x, paceX) = goAlong(wider, pace.dx, movement.dx);
    final (y, paceY) = goAlong(higher, pace.dy, movement.dy);
    BoxGeometry after(double part, double change) =>
        part == change ? next : BoxGeometry.lerp(expected, next, part / change);
    return (
      Offset(paceX, paceY),
      x == wider && y == higher
          ? null
          : BoxGeometry.join(after(x, wider), after(y, higher))
    );
  }

  /// How many times as large the letters are if they have this size now.
  Size growthTo(Size letter) => Size(
      letter.width / this.letter.width, letter.height / this.letter.height);

  /// How much the [next] room changes the width and the height of the box, if
  /// it has this [base] there. A limit that it doesn't reach changes nothing.
  Offset changeByRoom(BoxConstraints next, BoxGeometry base) {
    const visible = BoxGeometry.visible;
    final before = this.base.space, now = base.space;
    double of(double limit, double nextLimit, bool isReached) =>
        isReached && limit.isFinite && nextLimit.isFinite
            ? (limit - nextLimit).abs()
            : 0;
    return Offset(
        max(
            of(
                room.minWidth,
                next.minWidth,
                before.width <= room.minWidth + visible ||
                    now.width <= next.minWidth + visible),
            of(
                room.maxWidth,
                next.maxWidth,
                before.width >= room.maxWidth - visible ||
                    now.width >= next.maxWidth - visible)),
        max(
            of(
                room.minHeight,
                next.minHeight,
                before.height <= room.minHeight + visible ||
                    now.height <= next.minHeight + visible),
            of(
                room.maxHeight,
                next.maxHeight,
                before.height >= room.maxHeight - visible ||
                    now.height >= next.maxHeight - visible)));
  }

  /// How much the width and the height of the [room] would change with the
  /// [next] one.
  Offset changeOfRoom(BoxConstraints next) {
    double of(double a, double b) =>
        a.isFinite && b.isFinite ? (a - b).abs() : 0;
    return Offset(
        max(of(room.minWidth, next.minWidth), of(room.maxWidth, next.maxWidth)),
        max(of(room.minHeight, next.minHeight),
            of(room.maxHeight, next.maxHeight)));
  }

  /// The constraints that the box will have in the end, if nothing else
  /// changes, and the style that says where it was, if that is all of it.
  BoxConstraints room = const BoxConstraints();
  Style? style;

  /// The constraints that it would have with each of the styles that it is
  /// between.
  List<BoxConstraints>? rooms;

  /// If this is the answer to a question about a width or a height, how much
  /// that is with each of these styles.
  List<double>? lengths;

  /// What the parent will give back for this answer if the box is where it
  /// moves to, or at one [end] of the styles that it is between.
  double lengthAt(int? end) =>
      (end == null ? null : lengths?.elementAtOrNull(end)) ?? base.space.width;

  /// Where the motion of such an answer has started, if the parent had given
  /// the box something else than it had asked for, and whether that was less.
  ({double length, bool isLess})? start;

  /// Whether this answer doesn't go on from the last one, because of such a
  /// [start]. Nobody has seen the difference. But if a box around this one is
  /// on its own way, it has to find a new one from where it is.
  bool startsAnew = false;

  /// The [excess] at the next [moment], if the box has this [base] then, in
  /// the [next] room.
  ///
  /// It goes along with what keyframes do to the base. But if the parent had
  /// given the box less than it wanted, it wasn't on the way with them. So it
  /// stays there until its own way really starts, and then goes to where they
  /// are.
  ///
  /// The parent can also give the box more and more space. If the box only
  /// needs that in the end, it doesn't get larger at once. But if its [plan]
  /// says that it fills the room, it goes along with it. And if the parent says
  /// how large it is, that can also be what the box has asked for, unless it is
  /// aligned in there.
  Excess? excessOver(
      BoxGeometry base, BoxConstraints next, BoxPlan plan, Moment moment) {
    final excess = this.excess;
    if (excess == null) return null;
    final (more, :at) = excess;
    if (start case (:final length, isLess: true)) {
      return (
        BoxGeometry(Size(length, 0), Rect.zero, Rect.zero).minus(base),
        at: max(at, moment.left)
      );
    }
    final last = this.base, alignment = plan.selfAlignment;
    final isAligned = alignment != null;
    final whole = plan.margin.inflateSize(last.box.size);
    final isWider = !plan.fillsWidth &&
        (isAligned || !next.hasTightWidth) &&
        whole.width >= room.maxWidth - BoxGeometry.visible &&
        base.box.width > last.box.width;
    final isHigher = !plan.fillsHeight &&
        (isAligned || !next.hasTightHeight) &&
        whole.height >= room.maxHeight - BoxGeometry.visible &&
        base.box.height > last.box.height;
    if (!isWider && !isHigher) return excess;
    final held = BoxGeometry.sum(more, 1, last.minus(base), 1);
    // A box that is aligned in its space always takes all of that, and stays at
    // its place in there.
    final now = alignment == null
        ? held
        : BoxGeometry(
            more.space,
            more.box.topLeft -
                    alignment
                        .alongOffset(last.box.size - base.box.size as Offset) &
                held.box.size,
            held.content,
            held.anchor);
    return (
      BoxGeometry.join(isWider ? now : more, isHigher ? now : more),
      at: at
    );
  }

  /// What the content has said each time that the box asked it to find the
  /// [base].
  List<Answer> answers = const [];

  /// How much wider and higher the content still gets at this [base], because
  /// of other boxes in it.
  Offset rest = Offset.zero;

  /// What the box looked like, and whether keyframes had a say in where it was.
  Look? look;
  bool isByKeyframes = false;

  /// Whether the parent only gave back the size that the box had asked for.
  bool ownsWidth = false, ownsHeight = false;

  /// Whether the parent had given it less than that when it started to move.
  bool hadLessWidth = false, hadLessHeight = false;

  /// How much space there was in the box for its content.
  Size inside = Size.zero;

  /// What the content was told, to show it like that.
  BoxConstraints? given;

  /// How far it then looked out of its place on each side. That is less than
  /// nothing where it didn't get there.
  EdgeInsets overhang = EdgeInsets.zero;

  /// Where the [content] is seen on the way to this [goal]. Where it already
  /// was in its place, it stays there. Otherwise, a text that is laid out for
  /// the end could still break somewhere else.
  Rect seenOnTheWay(Rect content, {required Rect goal}) {
    bool isSame(double a, double b) => (a - b).abs() < BoxGeometry.visible;
    final before = geometry.content, now = overhang.inflateRect(content);
    final staysX =
        isSame(before.left, goal.left) && isSame(before.right, goal.right);
    final staysY =
        isSame(before.top, goal.top) && isSame(before.bottom, goal.bottom);
    return Rect.fromLTRB(
        staysX ? goal.left : now.left,
        staysY ? goal.top : now.top,
        staysX ? goal.right : now.right,
        staysY ? goal.bottom : now.bottom);
  }

  /// How much larger the box is than it would be on its own, because it had to
  /// [fitInto] what its parent gave it.
  BoxGeometry? fit;

  /// If the parent only gave back the size that the box had asked for, the box
  /// is as large as that, whatever its content has done since then. But if the
  /// box [isNew], it doesn't need more space than it has asked for.
  void fitInto(BoxConstraints constraints, {required bool isNew}) {
    final Size(:width, :height) = geometry.space;
    final given =
        isNew ? constraints.constrain(geometry.space) : constraints.biggest;
    final x = ownsWidth ? given.width - width : 0.0;
    final y = ownsHeight ? given.height - height : 0.0;
    if (max(x.abs(), y.abs()) < BoxGeometry.visible) return;
    final alignment = geometry.anchor;
    // If the box only uncovers its content, that is already as large as it will
    // be. So it only stays at its place in there.
    (double, double) contentAlong(double more, double alignment,
            double Function(Rect rect) lengthOf) =>
        (lengthOf(geometry.box) - lengthOf(base.box)).abs() >=
                    BoxGeometry.visible &&
                (lengthOf(geometry.content) - lengthOf(base.content)).abs() <
                    BoxGeometry.visible
            ? (more * (1 + alignment) / 2, 0)
            : (0, more);
    final (left, wider) = contentAlong(x, alignment.x, (rect) => rect.width);
    final (top, higher) = contentAlong(y, alignment.y, (rect) => rect.height);
    final fit = this.fit = BoxGeometry(Size(x, y), Rect.fromLTWH(0, 0, x, y),
        Rect.fromLTWH(left, top, wider, higher));
    geometry = geometry.plus(fit, 1);
  }

  /// Whether the content is as large as it wants to be, and not stretched.
  bool isNatural = false;

  /// How the content gets along with the width and the height of the box.
  ContentWay? alongWidth, alongHeight;

  /// Whether the content could be another one when the box started to move.
  bool hasNewContent = false;

  /// Below this size, the box fades, because it is closed at one end of its
  /// way. If it is 0, it doesn't.
  double fadeWidth = 0, fadeHeight = 0;

  /// How much of the box there is to see, from 0 to 1.
  ///
  /// A closed box can't be seen, but its border and its shadow don't get
  /// smaller together with it.
  double get visibility {
    double of(double size, double fade) => fade == 0 ? 1 : min(1, size / fade);
    final Size(:width, :height) = geometry.box.size;
    return min(of(width, fadeWidth), of(height, fadeHeight));
  }

  /// Decides whether the box fades. The [ends] are all styles that it is
  /// between, or the one that it moves to from the [last] frame, with the size
  /// that it has there.
  void fade(BoxTrace? last, List<(BoxPlan plan, Size size)> ends) {
    fadeWidth = _fadeBelow(last, ends, isWide: true);
    fadeHeight = _fadeBelow(last, ends, isWide: false);
  }

  double _fadeBelow(BoxTrace? last, List<(BoxPlan plan, Size size)> ends,
      {required bool isWide}) {
    const most = BoxGeometry.ajar;
    bool closes(BoxPlan plan) => isWide ? plan.closesWidth : plan.closesHeight;
    double of(Size size) => isWide ? size.width : size.height;
    if (ends.length == 1 && (!isOnTheWay || last == null)) {
      return closes(ends.first.$1) ? most : 0;
    }
    // How many of them don't close it, and how large it is with the largest.
    int open = 0;
    double size = 0;
    for (final (plan, sizeThen) in ends) {
      if (closes(plan) || BoxGeometry.isClosed(of(sizeThen))) continue;
      open++;
      size = max(size, of(sizeThen));
    }
    if (ends.length > 1) {
      return open == ends.length ? 0 : min(most, open == 0 ? most : size);
    }
    final start = of(last!.geometry.box.size);
    final before = isWide ? last.fadeWidth : last.fadeHeight;
    if (open == 0) return before > 0 ? before : min(most, start);
    return min(size, BoxGeometry.isClosed(start) ? most : before);
  }
}

/// What the content does while its box gets wider or narrower, or higher or
/// lower.
///
/// It [follows] if it already took all the space that it got. That can be less
/// than there was in the box, unless the box [wasFull]. It [fills] the box if
/// it also takes all of it at the end of the way. And it [hadRoom] if it was
/// already as large on this way as it will be in the end.
typedef ContentWay = ({
  bool follows,
  bool wasFull,
  bool fills,
  bool hadRoom,
});

/// How large the content is with these constraints, in a box with a style of
/// this [Look.kindOf].
typedef Answer = ({BoxConstraints constraints, int kind, Size size});

/// Asks the content how large it is, to find out where a box is.
class Questions {
  /// Asks how large it is now.
  Questions()
      : _before = null,
        _now = const [],
        _growth = const Size(1, 1);

  /// Finds out how large it would be if it still were as it was [before], with
  /// letters that are as many times as large as the [growth] says. All of these
  /// questions have just been asked, with the answers from [now].
  Questions.asBefore(List<Answer> before,
      {required List<Answer> now, required Size growth})
      : _before = before,
        _now = now,
        _growth = growth;

  final List<Answer>? _before;
  final List<Answer> _now;
  final Size _growth;

  /// Everything that the content has said.
  final answers = <Answer>[];

  /// Whether this is about the content as it is now.
  bool get areNew => _before == null;

  /// How large the content is with these [constraints], in a box with a style
  /// of this [kind]. If that has to be asked, [ask] does it.
  Size sizeWith(BoxConstraints constraints, int kind, Size Function() ask) {
    final size = areNew ? ask() : _sizeBefore(constraints, kind);
    answers.add((constraints: constraints, kind: kind, size: size));
    return size;
  }

  Size _sizeBefore(BoxConstraints constraints, int kind) {
    Answer? same;
    for (final answer in _before!) {
      if (answer.kind != kind) continue;
      if (same == null || answer.constraints == constraints) same = answer;
    }
    // Nobody has asked for that before.
    if (same == null) return _now[answers.length].size;
    final Size(:width, :height) = same.size;
    return constraints
        .constrain(Size(width * _growth.width, height * _growth.height));
  }
}

/// Something that a box has too much of, if as much of its way is left as [at].
/// It gets less together with that.
typedef Excess = (BoxGeometry geometry, {double at});

/// Something that has suddenly changed on the way of a box, like a line of text
/// that breaks.
///
/// The box needs some time to follow, so that it doesn't jump. This has nothing
/// to do with how much time there is until it is where it moves to: a line can
/// also break in the last moment.
class Surprise {
  /// Creates a surprise that has happened at this time.
  const Surprise(this.excess, {required this.since});

  /// What the box had too much of at that time, in seconds.
  final BoxGeometry excess;
  final double since;

  /// How long the box needs to get used to it, in seconds.
  static const length = 0.25;

  /// How much of the [excess] is left at this [time], from 1 to 0. It takes a
  /// moment until the box moves, and it comes to a gentle stop.
  double left(double time) {
    final left = 1 - clampDouble((time - since) / length, 0, 1);
    return left * left * left * (4 - 3 * left);
  }
}
