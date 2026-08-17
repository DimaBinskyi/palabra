import 'package:flutter/widgets.dart';

/// Every scrollable on «Словарь» hands the keyboard back when it is dragged.
///
/// Not a nicety — without it «Словарь» is a one-way trip. The screen's search
/// field is pinned in the app bar, so tapping it raises the software keyboard;
/// measured on an iPhone 16e the keyboard is 291pt tall and the shell's
/// `NavigationBar` sits in the bottom 64pt, i.e. entirely behind it. The Russian
/// and Spanish iOS keyboards have no hide key, tapping a row opens a word card
/// (and the field takes focus back the moment that card is popped), and the only
/// other escape is the segmented button — which unfocuses as a side effect of
/// changing what the screen is showing, which is not a thing a user does to put
/// a keyboard away.
///
/// So: once you searched, you could not reach «Сегодня», «Инбокс» or «Слово»
/// again. The capture screen was given exactly this treatment for exactly this
/// reason; the screen with the app's other text field was not.
///
/// It has to be on the EMPTY states too, and that is the half that is easy to
/// miss: «Ничего не нашлось» is the most likely thing to be on screen while the
/// keyboard is up, and a bare message has nothing to drag.
const dismissKeyboardOnDrag = ScrollViewKeyboardDismissBehavior.onDrag;

/// The other half of [dismissKeyboardOnDrag], and the half that is invisible.
///
/// A `ListView` whose content is shorter than its viewport REFUSES the drag —
/// `ScrollPhysics.shouldAcceptUserOffset` is false when `minScrollExtent ==
/// maxScrollExtent` — so no scroll notification is emitted and the keyboard
/// stays exactly where it is. Which means the gesture worked on a full list of
/// results and silently did nothing on «Ничего не нашлось»: two lines of text,
/// the one screen the user is guaranteed to be looking at with the keyboard up.
const alwaysDraggable = AlwaysScrollableScrollPhysics();
