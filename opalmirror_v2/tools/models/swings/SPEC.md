# First-person swing spec

Every swing change is checked against this list before it is pushed, with a GIF of each changed combo from the game camera
sent for review first. Rules come from playtest notes; add new
ones here as they come in.

## Every weapon

- **A real arm.** Shoulder, elbow, forearm and wrist only move within a person's range: forearm roll (pronation /
  supination) within about 75 degrees of rest; wrist bend within about 60 degrees across the palm or back and
  25-30 degrees to the thumb / little finger. No frame of a swing, or of a blend between swings, may break this.
- **No spinning.** The fist never turns over on the forearm. Roll about the forearm stays under about 45 degrees
  per phase (wind-up, release, follow-through); nothing ever loops round.
- **The weapon never spins in the hand.** The grip on the haft is fixed for the whole combo.
- **Reads like Mordhau.** A wind-up that coils the weapon back, one long fast release through the target, a
  follow-through that carries on past it. Fast chops, not slow glides.
- **Combos flow.** Each swing starts where the last one ended and the whole chain reads as one connected
  sequence. No swing changes path or rises awkwardly at the end.
- **Damage lands when the striking part arrives**, at the crosshair, and only with the part that should hit
  (edge, spike, head), never the haft or a flat side.
- **Never into the player.** The head stays at least 0.9 m from the camera; wind-ups read as over the shoulder,
  not clipping into the view.
- **The hand looks attached.** Forearm runs straight on from the wrist; we never see the underside of the fist or
  a gap at the wrist. At rest every weapon is held in the same natural fist.
- **Grip.** A relaxed hammer grip, knuckles facing outward, so the wrist stays nearly straight through swings.
- **The inside of the fist** (the curled fingers) never turns to face the player; it faces left or down.

## Hatchet

- Held fairly upright; chops straight down with the blade edge at the enemy; the edge is what hits.
- Finisher: a real one-handed axe chop (Mordhau heavy hand axe): fluid cock back over the shoulder, fast chop,
  deep follow-through. The arm never floats across to the middle of the screen.

## Sickle

- The blade is what hits.
- Swings never sit too far left or cut through the shield.
- The third attack must look like it would actually cut what it hits.

## Mace (maul head)

- Swing 1: overhead from over the right shoulder, reading as over the shoulder, not into the player.
- Swing 2: one clean path through the target; it must not change path or rise awkwardly at the end.
- Swing 3 (finisher): the inside of the fist faces fully to the left, never toward the player.

## Pick

The head has three points: **front spike**, **back spike**, **top spike** (along the haft, above the head).

- Swing 1: the front spike, overhead from the right (approved).
- Swing 2: the back spike, from a sweep that builds momentum first; the back spike leads and drives into the
  target, never the flat side of the head.
- Swing 3 (finisher): a spear-style stab with the top spike, haft levelled at the target.
- Wrist must not be bent far in any of these; loosen the grip and turn the knuckles outward if needed.

## Off hand

- Shield held at a natural angle at rest.
- Drinking a potion hides the weapon entirely.

## In the game
- Swings carry the arm's joint angles per key ("q"). The game poses the arm from them directly (scripts/Player/arm_rig.gd,
  Offhand3D.pose_rig): the hand and weapon on the hand, the forearm twisting along its length (elbow end unrolled,
  wrist end rolled with the hand). Blends between swings and to and from rest run through the joints.
- `python3 swings.py apply` writes the swings and ArmRig's arm data; never hand-edit either.
- No accidental wavy strokes. The check is advisory: it never blocks `apply`, and a stroke that bends on purpose (a whip through the target, like the pick's backhand `cross`) is welcome. Mark such a swing `"whip": True` and it is listed as meant instead of flagged. Do not flatten a swing just to pass. `python3 swings.py wavy` prints each swing's swerve (how far the striking point's fast stroke turns back against its main bend on screen, deg); `apply` names every swing over 15. It also prints how far the haft tips back against its turn and the hand doubles back (the weapon wiggling under a true head line); over 4 deg is flagged too. Fix a flagged stroke before pushing: put the keys' head positions on one line or arc, add `fill`, raise `hold`.
