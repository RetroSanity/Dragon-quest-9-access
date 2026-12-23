# Navigation and local map bakes

The navigation contributions retain the upstream controls and sound backend. D, P and Control+Home request the selected route. J and Control+End start, cancel, or resume Autowalk. Directions, the beacon, and Autowalk use the same terrain and target-approach logic. A selected destination can survive an expected room transition or a battle. During a transition, recheck the actual landing and destination before continuing.

## Source integration

The main script supplies the live map and interaction state. The navigation module owns floor geometry, obstacle and height constraints, reachability, and waypoint search. The request and worker modules define a portable copied-data interface for hosts that provide native worker admission. The upstream host can run the same planner in its cooperative Lua scheduler. The game continues to own collision, story gates, arrival triggers and input. A cached path still goes through current scene and interaction checks.

When hand-merging, bring the four new modules in together. The main-script changes between the map owner, nearby list and Autowalk sections share the same layout identity and cached scene. The later Directions and beacon sections call that planner, and the frame loop updates its field readiness and actual arrival. Preserve upstream speech, menu, audio and settings outside those seams. Regenerate the manifest after combining contributions.

## Rebuild map data locally

Use an owned US cartridge and a separate output directory outside Git. The existing upstream base map is an input to local qualification. The generated root candidates are a provenance check and a supplement. They do not cover every entry in the inherited base map.

1. Run `python -B tools/dq9-navigation/bake_map_components.py ROM OUTPUT/scene-components.zip`.
2. Run `python -B tools/dq9-navigation/bake_base_maps.py OUTPUT/scene-components.zip OUTPUT/root-candidates.bin --provenance OUTPUT/root-provenance.json --compare mod/dq9-access-maps.bin`.
3. Run `python -B tools/dq9-navigation/bake_room_overrides.py OUTPUT/scene-components.zip OUTPUT/legacy-room-overrides.bin`.
4. Run `python -B tools/dq9-navigation/bake_scene_variants.py OUTPUT/scene-components.zip mod/dq9-access-maps.bin OUTPUT/legacy-room-overrides.bin OUTPUT/dq9-access-local-maps.bin`. The catalogue retains component identity so the live scene can select each active floor and door state.
5. Put the resulting local map catalogue beside the candidate scripts in a local staging directory. Add any already qualified motion links, room routes, live door bounds, walk surfaces and sailing chart for the corresponding regression cases.
6. If a qualified local Access build already has the verified event volumes, export them with `python -B tools/dq9-navigation/event_volumes.py LOCAL_ACCESS_LUA OUTPUT/dq9-access-event-volumes.txt`. This reads the numeric records as data. For a qualified sailing chart use `python -B tools/dq9-navigation/sailing_labels.py ROM CHART OUTPUT/dq9-access-sailing-labels.txt`.

Some transitions, floor contacts, and generated-grotto and sailing cases depended on separate local native replays. Keep those verified data files and inputs in local staging. The general collision generator does not qualify those route-specific sidecars. The submission does not introduce the executable, cartridge data, generated native game source or the additional private sidecars to Git.

## Grotto routing

A standard installation reads the current grotto's tile models and supplemental stair collision after the game publishes the floor. The planner uses the actual placements, including their quarter turns. The five boss arenas use the installed base map catalogue. Players can start Directions and Autowalk with a normal Access installation.

The existing Lua navigation timer budgets the snapshot and discards it when the room or its underlying layout changes. The pathfinder consumes copied triangle data. The optional legacy mesh file can still help hosts that lack the live layout. The dedicated live-mesh fixture checks rotation, the native stair model list and invalid data without game assets.

## Offline replay

Set `DQ9_TEST_MOD` and `DQ9_BAKE_DIR` to the candidate stage. Set `NAV_LOCAL` to its local map catalogue path. The Lua fixtures accept a Lua 5.4 interpreter. The Python launcher can use a compatible Lua 5.4 DLL named by `DQ9_LUA_DLL`. The fixtures that exercise exact live maps and landings require their qualified local data from step 5.

Start with `tests/nav_layout_fixture.lua`, `tests/nearby_loot_turn_fixture.lua` and `tests/room_arrival_fixture.lua`. Then exercise `tests/autowalk_fixture.lua` with and without `DQ9_COOPERATIVE_ONLY=1`. The mock host uses the actual Lua field loop. Further fixtures cover varied event states, light bridges and stairs, grotto stairs and chests, and distinct sailing landings. These are offline replays. End-to-end gameplay and live frame pacing on upstream main still need testing.

## Starflight Express

Generate the named landing sites with `python -B tools/dq9-navigation/bake_starflight_landings.py ROM OUTPUT/dq9-access-starflight.txt`. Place the resulting data file beside the installed Lua scripts. The ROM and generated catalogue stay local. With the aircraft in flight, select a landing in Exits and use the usual Directions or Autowalk control. Its list order remains stable while the aircraft moves. W reports whether the aircraft can land over the current point. The aircraft continues coasting at arrival. Press A to land manually.
