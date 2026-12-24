import 'dart:math' show max, min;

import 'package:animated_styled_widget/src/box_geometry.dart';
import 'package:animated_styled_widget/src/look.dart';
import 'package:animated_styled_widget/src/style.dart';
import 'package:animated_styled_widget/src/style_animation.dart';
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
  }) : geometry = _at(moment, base, excess, speed, share, [
          for (final surprise in surprises)
            (surprise.excess, surprise.left(time)),
        ]);

  /// Where a box comes from that nobody has seen before.
  BoxTrace.first(BoxGeometry geometry)
      : this(geometry, motion: -1, turns: 0, moment: Moment.end);

  static BoxGeometry _at(Moment moment, BoxGeometry base, Excess? excess,
      BoxGeometry? speed, Size share,
      [List<(BoxGeometry, double)> others = const []]) {
    // If keyframes take over a part of the size, that part is not there any
    // more.
    double part(double now, double before) => now < before ? now / before : 1;
    final x = part(moment.share.width, share.width);
    final y = part(moment.share.height, share.height);
    // On its own, one of them could be too much for the size of the box. So
    // this is about all of them together.
    BoxGeometry sum = BoxGeometry.none;
    void add(BoxGeometry excess, double times) =>
        sum = BoxGeometry.sum(sum, 1, excess, times);
    void addOwn(BoxGeometry excess, double times) =>
        add(x == 1 && y == 1 ? excess : excess.withPartOfSize(x, y), times);
    if (excess case (final excess, :final at)) addOwn(excess, moment.left / at);
    if (speed != null) addOwn(speed, moment.push);
    for (final (excess, times) in others) {
      add(excess, times);
    }
    return base.plus(sum, 1);
  }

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
  final bool isDirect;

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
  /// box goes on like this until both are there.
  bool isUnderWay = false;

  /// Finds out whether the box [isUnderWay] after the [last] trace.
  void goOnAfter(BoxTrace? last, {required bool contentGoesOn}) =>
      isUnderWay = isOnTheWay ||
          hasAsked && (contentGoesOn || last != null && last.contentGoesOn);

  /// Where the box is at another [moment] of the same motion, if it has this
  /// [base] then, and if there were no [surprises].
  BoxGeometry at(Moment moment, {BoxGeometry? base}) =>
      _at(moment, base ?? this.base, excess, speed, share);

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

  /// What the content has said each time that the box asked it to find the
  /// [base].
  List<Answer> answers = const [];

  /// What the box looked like, and whether keyframes had a say in where it was.
  Look? look;
  bool isByKeyframes = false;

  /// Whether the parent only gave back the size that the box had asked for.
  bool ownsWidth = false, ownsHeight = false;

  /// What the content was told, to show it like that.
  BoxConstraints? given;

  /// How far it then looked out of its place on each side. That is less than
  /// nothing where it didn't get there.
  EdgeInsets overhang = EdgeInsets.zero;

  /// If the parent only gave back the size that the box had asked for, the box
  /// is as large as that, whatever its content has done since then.
  void fitInto(BoxConstraints constraints) {
    final Size(:width, :height) = geometry.space;
    final x = ownsWidth ? constraints.maxWidth - width : 0.0;
    final y = ownsHeight ? constraints.maxHeight - height : 0.0;
    if (max(x.abs(), y.abs()) < BoxGeometry.visible) return;
    final excess = Rect.fromLTWH(0, 0, x, y);
    geometry = geometry.plus(BoxGeometry(excess.size, excess, excess), 1);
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
    double below(double before,
        {required double Function(Size size) of,
        required bool Function(BoxPlan plan) closes}) {
      const most = BoxGeometry.ajar;
      // How large it is with those that don't close it.
      final open = [
        for (final (plan, size) in ends)
          if (!closes(plan) && !BoxGeometry.isClosed(of(size))) of(size),
      ];
      if (ends.length > 1) {
        return open.length == ends.length
            ? 0
            : min(most, open.isEmpty ? most : open.reduce(max));
      }
      if (!isOnTheWay || last == null) return closes(ends.single.$1) ? most : 0;
      final start = of(last.geometry.box.size);
      if (open.isEmpty) return before > 0 ? before : min(most, start);
      return min(open.single, BoxGeometry.isClosed(start) ? most : before);
    }

    fadeWidth = below(last?.fadeWidth ?? 0,
        of: (size) => size.width, closes: (plan) => plan.closesWidth);
    fadeHeight = below(last?.fadeHeight ?? 0,
        of: (size) => size.height, closes: (plan) => plan.closesHeight);
  }
}

/// What the content does while its box gets wider or narrower, or higher or
/// lower.
///
/// It [follows] if it already took all the space that there was. It [fills] the
/// box if it also takes all of it at the end of the way. And it [hadRoom] if it
/// was already as large on this way as it will be in the end.
typedef ContentWay = ({bool follows, bool fills, bool hadRoom});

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
    final left = 1 - ((time - since) / length).clamp(0.0, 1.0);
    return left * left * left * (4 - 3 * left);
  }
}
