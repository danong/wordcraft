# Enemy ink study

Design proposal only. Test at normal play speed before producing a full set of plates.

## What the player should see

A wet blue creature takes a gold hit. A hairline of bare paper opens across its ink and forks through the wet creatures behind it. Their bodies briefly pick up the same gold edge. The dry runner between them keeps moving untouched. A player should be able to describe Conduct from this sequence without seeing the discovery stamp.

Keep the existing division of materials. Type is construction, relief joins words, watercolor on paper is friendly influence and scorched substrate is terrain. Enemies are moving pools of dense printing ink. Status changes the ink itself. A reaction shows what happens when two inks meet. Reserve the strongest light-to-dark contrast for that instant.

## Persistent state

Keep the silhouette, eyes and health stroke stable. Replace tiny satellite emblems and full-body tint with a broad, irregular area of pigment clipped inside the body, leaving a dark keyline. Use the same pigment as the tower. Show gauge decay by exposing more of the original black ink. Keep a readable sliver until expiry. Test a compressive fill curve against high Water bonuses. Leave a clean gap between the body and any ground effect.

Give each pigment one large distinguishing edge that survives phone scale. Fire bites upward, Water pools along a level tide line, Ice cuts a facet, Nature branches, Earth settles into broken strata, Wind drags a tapered streak and Lightning splits in a sharp step. Try silhouettes in grayscale first. Drop fine detail before increasing size.

Read active control from its timer independently of residual gauge. Freeze locks the pose and traps the body in a hard, pale rim, even after the pigment is spent. Stun briefly interrupts the contour with a sharp offset impression. Avoid continuous particles and repeated pulses on refresh.

## Reaction studies

Use a brief bare-paper cut at contact, followed by a larger mark that shows the actual consequence. Let the incoming color meet the existing stain before it disperses. Keep the mark legible after a lethal hit. Use the recorded event for special attacks without inventing a previous stain.

| Result | Material action |
| --- | --- |
| Conduct | A thin fork cut through dark wet ink, gold along one edge. Trace only recorded jumps and suppress duplicate chain art. |
| Wildfire, Growth, Swirl, Dust | Transfer pigment to each recipient. Try spatters, capillary branches, a curled dry brush and granular skips respectively. End with a matching stain on the recipient. |
| Overload | A compressed two-color ink burst breaks outward in blunt radial wedges. Briefly echo the impact on damaged bodies. |
| Steam, Mud | Lift pigment to expose paper or pool sediment into a dark broken perimeter. Follow the real field radius and lifetime. Keep route arrows visible. |
| Freeze, Shatter | A pale facet closes around the silhouette. A physical strike breaks that same shape outward into a few sharp pieces. |
| Melt, Fracture | Collapse the pigment into a downward run or split a dense impression along a jagged fault. Keep these single-target marks tight. |

## First playable pass

1. Capture a baseline and repeat an identical encounter with Water, Fire and Ice on all three enemy silhouettes. Include gauge depletion, refresh, dense overlap and a strong friendly wash.
2. Prototype Conduct, Steam and Freeze into Shatter. Use the existing 0.52 second window as a starting point. Try 60 ms of contact, 160 ms of transfer and 300 ms of settling. Live fields and control follow simulation timers. Keep existing discovery and Dictionary engravings as the printed record.
3. Compare short clips at fitted phone and desktop sizes, zoomed and reduced motion. In reduced motion hold the resolved impression and actual connections without traveling strokes. Check lethal hits, repeated volleys and unrelated enemies crossing the effect. Can a viewer pick out the primed enemy, point to the recipients and tell when a field or freeze ends without labels? If any answer is unclear, simplify the competing marks first.

Start in src/presentation/ink.gd and src/board_view.gd. Keep rendering downstream of Combat.Reaction and EnemyStatus. Inspect src/combat_feedback.gd for merged events that lose recipients. Reuse the existing effect budget and test Web frame time under dense spread before expanding the set.
