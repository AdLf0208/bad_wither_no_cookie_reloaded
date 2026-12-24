# Bad Wither No Cookie Reloaded — port notes (server-only/logic)

Ported from **Bad Wither No Cookie Reloaded** (`bwncr`, MIT, Kreezxil /
Eleksploded; jar `bwncr-neoforge-1.21.1-3.20.4.jar`, Minecraft Java 1.21.1
NeoForge 21.1.116) for Minecraft 26.3.

**Current package: 0.2.0, the flat SDK format** (`api = "0.2"`, nightly
`0b14f8acfd97fa2c750e42795249dcc981178ca4`, mixins `e59da909…`) — one `.hmod` carrying the
code and the lang files. See [`## Migration to the SDK format`](#migration-to-the-sdk-format)
at the end for the file map, the hook table, the traps and the ladder; **the sections below it
are the 0.1.0 history** (the retired `.hnmod` on pin `1d63e0a5`, mixins `5a64af93`) and are
kept unedited for the record, including their now-outdated claim that the suppression half has
no hook.

Status: **ported-partial — slice 1**, now with the suppression carried. The 0.1.0 slice ported
the mod's decision policy, its config, its `/bwncr` command and its `/bwncr listen` sound-name
feed, and recorded the actual behaviour — *replacing a sound with nothing before the client
plays it* — as a blocked gap because no "a sound is about to play" hook was stamped at
`1d63e0a5`. The SDK at `0b14f8a` **does** stamp it: `Hooks::play_sound` is NeoForge's
`PlaySoundEvent`, and its `sound` may be set to `None`. The migration therefore closes that gap
([`## Migration to the SDK format`](#migration-to-the-sdk-format), "The gap this migration
closes"). What is *not* proven is the audible half in game: `horizon-launcher` is not installed
here, so no game carrying this package could be built (recorded as a gap).

The carried lang files are at the package root (`assets/bwncr/lang/`), so one file installs the
content and the code. The port stays **local-only until the maintainer approves publishing**
(ARCHITECTURE.md §8, licence rank 0).

## Class and tier; the brief's premise (0.1.0, unchanged)

`server-only` / `logic` (the ledger row), core, P0, MIT (rank 0). The row's
class is about the *kind* of mod (an admin/server comfort feature); the jar's
behaviour is client-side (a `PlaySoundEvent` listener registered only when
`FMLEnvironment.dist.isClient()`, `BadwitherNoCookieNeoForge.java:28`). The tier
is right: pure logic, no machines or content.

**The brief's slice-1 premise is false and is not ported.** It described
"stop the wither (and its skulls) from destroying blocks and mobs". The jar
contains no block, damage, explosion or loot code — only five sound rules
(`SoundHandler.java:24-70`) and a config (`BWNCR_Config.java:23-47`). The name
is historical. Per the campaign rule "a brief may not invent a mod's contents
from its name / the artefact wins", the port implements what the jar does and
records the discrepancy (`FINDINGS.md` §3). The brief's own step 2 asks
"…mob damage, item destruction, **sounds?**", so the answer is "sounds only".

## Behaviour (jar + 1.21.1 source)

Analysis clone: `https://gitlab.com/kreezxil/BadWitherNoCookie` branch `1.21.1`
at `112fa60559f1152141eb38515c9b85ada36b3b9f` (`2026-05-24`, version 3.20.4 —
the jar's build); the clone was deleted after these notes.

1. A sound about to play is replaced with nothing when its name matches
   (`SoundHandler.java:27-59`):
   - `entity.wither.spawn` (exact) or `entity.wither.death` (case-insensitive)
     and `silenceWither`;
   - `entity.wandering_trader.ambient` or `entity.llama.ambient`
     (case-insensitive) and `silenceTrader`;
   - `entity.ender_dragon.death` (exact) and `silenceDragon`;
   - `entity.lightning_bolt.thunder` (exact) and `silenceLightning`;
   - any name in `silenceUs` (exact, case-sensitive) — the default list holds a
     single empty string, which matches nothing.
2. Defaults (`BWNCR_Config.java:23-47`): all four switches `true`,
   `silenceUs = [""]`, `debugMode = false`.
3. `/bwncr listen` toggles a mode that prints every heard sound name
   (`NeoForgeListenCommand.java:17-38`, `SoundHandler.java:61-67`), so a player
   can discover names for `silenceUs`.
4. `debugMode` is console logging of every intercepted name.

The port adapts the names by stripping Horizon's `minecraft:` prefix before
comparing (Horizon's sound ids are `minecraft:entity.wither.spawn` where
NeoForge's event name is `entity.wither.spawn`); the policy accepts both.

## Hooks

| Hook | Helper | What it does |
|---|---|---|
| `server_about_to_start` (v1, HEAD) | `about.rs` | Reads/creates `config/bwncr-common.toml` (API 3 + `config_dir` API 26). |
| `register_commands` (v1, HEAD) | `register.rs` | Declares `/bwncr …` usages (API 8). |
| `perform_command` (v1, HEAD) | `perform.rs` | Answers the player's `/bwncr` line (API 8). |
| `client_packet` (v1, HEAD) | `packet.rs` | Names the sound packets the server sends (`Sound`, `SoundEntity`, global `LevelEvent`), for `/bwncr listen`/`heard` (API 408). |

`client_packet` is the honest substitute for `PlaySoundEvent`: it observes the
sound as the client receives it (via `Game::remote_sound_name`, and vanilla's
global-event names from `level_particles.rs:330-334`) but cannot cancel it.

## Commands

| Command | Level | What it answers |
|---|---|---|
| `/bwncr`, `/bwncr status` | 0 | `bwncr: silenceWither=… silenceTrader=… silenceDragon=… silenceLightning=… custom=N debug=… listen=…` |
| `/bwncr check <sound>` | 0 | `bwncr: <sound> -> SILENCE (<rule>)` or `-> ALLOW` |
| `/bwncr listen` | 0 | `bwncr: listen on/off` (upstream's `/bwncr listen`) |
| `/bwncr heard [n]` | 0 | the newest heard names (`bwncr: heard k of m: …`) |
| `/bwncr silence <sound>` / `allow <sound>` | 2 | edits `silenceUs`, rewrites the config |
| `/bwncr reload` | 2 | re-reads the config |

`check` is the harness command the brief asked for: it reports the exact
decision with its rule, so the e2e asserts the policy rather than guessing.

## Pure engine (`runtime.rs`, 15 tests)

`Config` (defaults/parse/format of the upstream `[general]` keys),
`decide` (the five rules, upstream order, case quirks, `minecraft:`
normalisation), `set_custom`/`remove_custom`, `global_event_sound`
(1023/1028/1038, as `level_particles.rs` names them), and `Feed` (the newest
32 heard names). The parser reads NeoForge's one-line and multi-line string
lists.

## Verification

- **TDD:** 15 tests written before the implementation;
  `ports/_shared/evidence/bwncr/unit-tdd-red.log` shows the stubbed engine
  **11 failed, 4 passed**, and `unit-tdd-green.log` shows **15 passed** after
  the implementation (a red test also caught a real `[""]` list bug before it
  shipped). `cargo fmt --all --check` and
  `cargo clippy --all-targets --locked --offline -- -D warnings` are clean.
- **Ladder at `1d63e0a`, via `ports/tools/build-slot.sh`:** `stage → check →
  test → build`, all `cargo_exit: 0`; `check` **0 warnings**
  (`evidence/bwncr/ladder-check.log`), embedded tests
  `game::bwncr::tests` **15 passed, 0 failed** with 1240 filtered out
  (`ladder-test.log`); that log predates the final cleanup (one unused import
  in `support.rs`, outside the tested module) and the final sources were
  re-verified by `check` (0 warnings) and the full e2e — `VALIDATION.md` note
  (b). Fast build OK (`ladder-build.log`).
- **`tools/e2e.sh` PASS** (`evidence/bwncr/e2e-pass.log`): defaults, all five
  rule families (including the prefixed and upper-case forms), a custom
  add/remove with the config rewritten, the `/bwncr listen` → `/playsound` →
  `/bwncr heard` round trip (the feed really saw
  `minecraft:entity.cow.ambient`), and the carried `.hmod` loading on the
  shared unmodded game as `content from 1 mod(s)`. Transcript:
  `PASS: defaults, upstream rules, custom list, config file, listen feed, hmod
  load, unmodded control` + `EXIT:0`.
- **Controls (both must fail, and do):** `NEGATIVE=1` expects an
  `ALLOW` for `entity.wither.spawn` and exits **1**
  (`evidence/bwncr/e2e-negative.log`, `FAIL: … missing '… -> ALLOW'` +
  `EXIT:1`); `SELFTEST=1` runs the assertion against a wrong transcript and
  exits **1** (`e2e-selftest.log`). The unmodded shared game answers
  `/bwncr status` with vanilla's `Unknown or incomplete command`.
- **Log audit:** `python3 ports/tools/check-e2e-logs.py bwncr --strict` →
  `logs=6 ok=6 missing-exit=0 bad-exit=0` (exit 0), including the three
  embedded legs (`e2e-embedded.log`, `-negative`, `-selftest`).
- **Not applicable, recorded honestly:** `tools/test_template.py` and
  `tools/test_stage.py` are the *template's* self-tests for its one-injection
  example bundle (they assert exactly 1 injection and 1 module against a tiny
  fixture with no hook catalog), so they cannot pass for a four-injection
  named-hook bundle; the campaign ladder above is what was run.
- **Artifacts (version `0.1.0`, the port's version — playbook §1.7; the bytes
  below supersede the `3.20.4` ones in `VALIDATION.md`'s history):** content
  `.hmod` **2,101 B**, SHA-256
  `7d2a8895bfd9f94fb0f54b605fbe3b316af5dc505a0bb9036e2be645c1a84125`
  (`horizon-mod.toml` + the 3 upstream lang files); native `.hnmod`
  **14,483 B**, SHA-256
  `aac8cd3ec64f29a28826779d5c58264d0eb0bad15d8797d283884e5e443ca6d2`
  (`horizon-native.json` `version: 0.1.0`, `hooks: 408` + `mixins/bwncr/*.rs|toml`
  + the embedded `mixins/bwncr/data/bwncr-content.hmod`; `cargo horizon-mod check
  --kind native-mod` at the pin exits 0 — run with the pin's own prebuilt
  `target/fast/cargo-horizon-mod`, since the subcommand is on neither box's
  `PATH`). Both live in place, the `.hmod` in `content/` and the `.hnmod` beside
  it in the port root, and both rebuild to the same hashes (`package-embed.log`,
  two runs). The embedded copy is byte-identical to `content/bwncr.hmod`
  (`7d2a8895…4125`), which `tools/package.py` enforces on every run.

Skills: superpowers/using-superpowers,brainstorming,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices (fmt, clippy `-D warnings`, tests, owned `Action` instead of a borrow of a local, no clone-to-satisfy-borrowck)

## Embedded content (AE2 pattern)

The registry stores **one file per project** (playbook §1.0), so a port with both
halves could not be listed faithfully. This bundle now carries its content,
exactly as the merged AE2 entry does:

- **`mixins/bwncr/data/bwncr-content.hmod`** is the built `content/bwncr.hmod`,
  byte for byte (2,101 B, `7d2a8895…4125`). `tools/package.py` packs the
  bundle's top-level `.rs`/`.toml` **and** everything under `data/` as
  `mixins/<id>/data/…`, with fixed zip timestamps, and refuses a
  `data/<id>-content.hmod` that is not byte-identical to `content/<id>.hmod`.
- **`mixins/bwncr/embedded_content.rs`** with the `embedded-content`
  `[[injection]]` (`target = "horizon_client::game::mods::content_root"`,
  `kind = "HEAD"`, `cancellable = true`, bindings `root`/`enabled`/`dev`)
  compiles the file in with `native_data!` (API 41), writes it to
  `.horizon-cache/bwncr-embedded-content.hmod` when the copy on disk differs,
  appends it to the dev-mod list and returns its `content_root`. The helper
  calls `content_root` once more and stops at its own `dev.contains(&file)`
  guard (AE2's one-level recursion). An unwritable cache logs a warning and
  `Continue`s (no content) instead of failing the game.

**What "the content exists" means for this mod.** Its `.hmod` carries only the
three upstream **lang files** — no block and no item id — so the proof is the
loader's own line, `Horizon: content from 1 mod(s) in …/.horizon-cache/…`, plus
the written file being byte-identical, not an id that resolves. The control
launches the same binary with `.horizon-cache` replaced by a plain file: no
content mod loads, while `/bwncr status` still answers from the code — so the
difference between the runs is exactly the embedded content, and the PASS is not
vacuous.

This makes the `.hnmod` the single listable artifact of this port. It does not
change the recorded **gap**: the mod's actual silencing still has no hook at the
pin (`## Gaps`), so what ships is the policy, the config, the commands and the
heard-sound feed, not the cancellation.

### In-game transcript (quoted from `e2e-embedded.log`)

```
== launch (world BwncrE2E, one bundle, no --dev-mod) ==
== control: the same game with no embedded content file ==
OK: the code still answers in the control
  without the embedded file: no content mod loaded, /bwncr still answers from the code
  embedded content: 2008 B at /tmp/opencode/bwncr-home.jgyESK/.horizon-cache/bwncr-embedded-content.hmod, identical to content/bwncr.hmod, loaded as 1 content mod
OK: status reports upstream's defaults
OK: an unrelated sound is allowed
OK: the played sound reached the feed
PASS: one bundle, no --dev-mod: defaults, upstream rules, custom list, config file and listen feed all work, the embedded content loaded as 1 content mod, and the control loaded none while the code still answered
EXIT:0
```

Both fail-capable legs exit 1: `EMBEDDED=1 NEGATIVE=1`
(`e2e-embedded-negative.log`, `FAIL: NEGATIVE=1 expects an allow` +
`EXIT:1`, after the control and the full launch) and `EMBEDDED=1 SELFTEST=1`
(`e2e-embedded-selftest.log`, `FAIL: selftest: …` + `EXIT:1`).

## Version

The registry version is the **port's** version, not the original mod's
(playbook §1.7), so a partial port ships **`0.1.0`**: `content/horizon-mod.toml`
and `mixins/bwncr/horizon-mixin.toml` `[mod] version` carry it, and
`tools/package.py` copies the latter into `horizon-native.json` — entry, file and
release therefore agree. The `3.20.4` strings that remain are provenance
(comments naming the jar the port came from). `Cargo.toml`'s crate version is
still `3.20.4`; no packaging tool reads it and it is in neither artifact —
published ports already ship that way (`botanypots`, `disenchanting_table`).
It was a **manifest-only** change: no id, hook, binding, content or behaviour
file moved, so no e2e was re-run.

## Gaps

- **The suppression itself is not carried.** The pin has no client "a sound is
  about to play" hook: `native-hooks.json` has no sound/audio hook, and
  `play_sound_to` is still `@API:play_sound_to@` (pending, unstamped). The
  named hook request is NeoForge's `PlaySoundEvent` — sound id, category,
  position, volume, pitch, **cancellable**. Until it is stamped the port cannot
  silence anything; `/bwncr` reports the decisions the hook will use.
- **`/bwncr listen` prints through `/bwncr heard`, not live.** Upstream sends
  each name to the player's chat as it arrives (client-side). The port records
  the last 32 names, and the server command prints them, because the client
  `client_packet` hook has no client-chat helper in this slice. The feed reads
  the packets, so the names are the real ones.
- **Level-event sounds are named only where vanilla's table names them**
  (1023 wither spawn, 1028 dragon death, 1038 end-portal spawn). Other numeric
  level events appear as `minecraft:level_event/<id>`; they are not resolved
  through the packet's numeric id to a name.
- **`/bwncr` is a server command, not a client one.** Upstream registers it as
  a client command (`RegisterClientCommandsEvent`) for the performer only. On a
  server all players see the same config; `silence`/`allow`/`reload` need
  operator level 2, the rest level 0.
- **Config file shape is ours, key-compatible.** The keys (`silenceWither`,
  `silenceTrader`, `silenceDragon`, `silenceLightning`, `silenceUs`,
  `debugMode`) and defaults are upstream's; the comments and list layout are
  the port's own, and NeoForge's richer TOML (dotted tables, escapes beyond
  `\"`/`\\`) is not read.
- **No GUI.** Upstream's config screen (`ConfigurationScreen`) and the Fabric
  Mod Menu integration are not carried; the file and `/bwncr` are the surface.
- **The wither-griefing behaviour the brief described is impossible at the pin
  even as a separate port:** the wither's periodic block destruction is a
  direct `MobEvent::BreakBlock` (`mobs/wither.rs:434-472` → `game/creatures.rs:3064`),
  not an explosion; `destroy_block` is players-only and `explosion_detonate`
  covers only the skull's blast (`FINDINGS.md` §5).

## Licence

MIT (the jar's `META-INF/neoforge.mods.toml` `license="MIT"`; upstream
publishes no LICENSE file, so `LICENSE` carries the MIT text with the jar's
authors named and that provenance note). Rank 0 — derivatives allowed, but the
port stays local-only until the maintainer approves publishing
(ARCHITECTURE.md §8). The pack jar is kept at
`ports/_shared/licence-cache/bwncr-neoforge-1.21.1-3.20.4.jar`
(SHA-1 `dd7920e1…2875`, the pack record's hash).

## Review repairs (PR #615, 2026-11-11)

Review: `ports/_shared/horizon-mods/reviews/pr-615-bwncr.md` (CHANGES_REQUESTED, 1 item + follow-up).

| Reviewer's item | This job |
|---|---|
| [P1] artifact not staged in the registry | **orchestrator** (no write access) |
| upstream publishes no LICENSE; "supply an authoritative grant … or clearly segregate independently original permitted files" | **answered with the artefact**: the jar the pack ships (`bwncr-neoforge-1.21.1-3.20.4.jar`, `META-INF/neoforge.mods.toml`) declares `license="MIT"` with `authors="Kreezxil, Eleksploded"`. `LICENSE-NOTICE.md` now quotes that file and line, records that the upstream tree at the analysed revision has no licence file, and states that the only upstream-derived content in this port is the three language files — the block, item, model and texture are this campaign's own work |
| the archive contains no LICENSE/NOTICE | **fixed** by the packager (`mixins/bwncr/LICENSE` + `LICENSE-NOTICE.md`) |
| "the entry expressly says suppression is not implemented" | kept, and made more prominent: the description opens with "implementing it changes no sound" and names the missing `PlaySoundEvent` hook |

A residual uncertainty (the jar's `license` attribute is upstream's own declaration, but
there is no separate licence file) is stated in the notice rather than papered over. If
the reviewer still requires a signed grant, that is a maintainer decision, not a code fix.

Artifact: `bwncr.hnmod` **18,366 B** `3e8bff4626389f106d64c2bd7019b96ee7a3216883d472607960efceea5605d3`
(content `bwncr.hmod`).

## Migration to the SDK format

Migrated 2026-11-18 from the retired `.hnmod` container (Horizon's mod-API merge #16941,
launcher ≥ 0.2.70, PR #17992) to the flat SDK package at nightly
**`0b14f8acfd97fa2c750e42795249dcc981178ca4`**, mixins
**`e59da9094f0c2fdda6c627fe9eff22dec6a906f0`**, `package_format` 6, `content_api` 0.2.
Version **0.2.0**. This is a **first publication**: the old `.hnmod` submission was never
merged, so there is no closed PR to supersede and the changelog says so.

Reference recipes: `ports/imfast/notes.md` → "Migration to the SDK format" (the mechanical
16-step recipe and its fifteen traps), `ports/comforts/src/lib.rs` for the shape of a config
declared through `register_configs`/`config_loading`, and `ports/enderstorage/src/support.rs`
for `register_commands` + `run_mod_command` + `Commands::feedback`.

**Order of work (the brief's traps 1, 5, 6 and 21):**

1. the retired paths left the project root **before the first build**, into
   `ports/_shared/evidence/bwncr/retired-hnmod-0.1.0/` (`mixins/`, `content/`,
   `compatibility.json`, `rust-toolchain.toml`, the old `Cargo.toml`, `bwncr.hnmod`, and the
   old tools) — `cargo horizon-mod build` refuses a root holding package paths it does not
   know;
2. `content/assets/` **moved** (not copied) to the package root as `assets/`, and the three
   language files were diffed against the retired copy: **unchanged** — `en_us.json` 1,200 B
   `bde40b73…`, `es_ar.json` 1,303 B `5058489c…`, `pt_br.json` 1,249 B `8daa0c2b…`;
3. `src/runtime.rs` was `cp`ed from `mixins/bwncr/runtime.rs` and proved with `cmp`;
4. `cargo test` ran on the new crate **before any glue existed**: the 15 runtime tests passed
   with `src/lib.rs` holding nothing but `pub mod runtime;`;
5. only then was the glue written — first as `todo!()`, so the six glue tests failed
   (`sdk-test-red.log`: **15 passed, 6 failed**, runtime green and glue red in the same run),
   then implemented (`sdk-test.log`: **21 passed, 0 failed**).

### The gap this migration closes (read the artefact, not the old note)

The 0.1.0 notes say the pin has no "a sound is about to play" hook, and that was true at
`1d63e0a5`. **It is not true of the SDK.** Measured from
`.horizon/sdk/api/crates/horizon-mod-vocab/src/hooks/sound_events.rs` and the generated trait:

```text
fn play_sound(&self, context: &dyn LoopContext, event: &mut PlaySoundEvent<'_>);
// PlaySoundEvent { instance: u64, starting: bool, original: &SoundPlay,
//                  sound: &mut Option<SoundPlay> }
```

and its own doc says: *"A sound is about to play (`PlaySoundEvent`, vanilla's `SoundEngine.play`)
… Edit `sound` … **or set it to `None` to play nothing**. It is asked … for every sound the
client plays … Client-side only."* — which is exactly the listener upstream registers
(`SoundHandler.java`, `BadwitherNoCookieNeoForge.java:28`, client only) and exactly what it
does with the event (sets the result to `null`).

So the port asks the policy there: [`support::apply`](../bwncr/src/support.rs) calls
`runtime::decide` on `event.original.identifier` and sets `*event.sound = None` when the answer
is `Decision::Silence(_)`. That line has its own fail-capable tests (six of them, run with
`cargo test` without a game), so the glue is not a claim. The *audible* half is still unproven
in game — no launcher here — and is recorded as a gap, not asserted.

The two `play_level_sound_at_position`/`_at_entity` hooks (both sides, `cancel: &mut bool`)
would also silence level sounds, and NeoForge's `PlayLevelSoundEvent` is their counterpart; the
port uses `play_sound` because it is the whole-engine moment upstream hooks, so a custom sound
name in `silenceUs` works for UI and level sounds alike. Recorded as the alternative shape, not
used.

### File map (old `.hnmod` → SDK package)

| Old | New |
|---|---|
| `horizon-mixin.toml` (`[mod]`, `[compatibility]`, 2 `[[module]]`, 5 `[[injection]]`) | `horizon-mod.toml` (`id`/`name`/`version`/`api`/`side`/`capabilities` + `[native]` game/horizon/mixins) |
| `Cargo.toml` (`[lib] path = "mixins/bwncr/runtime.rs"`, `[workspace] members = ["tools/audit"]`) | `Cargo.toml` (`src/lib.rs`, one dependency: `horizon-mod-api` from `.horizon/sdk/`) |
| `mixins/bwncr/runtime.rs` (crate lib + injected module `crate::game::bwncr`) | `src/runtime.rs` — **byte-identical** (`0b300267…f04b48`), `pub mod runtime;` |
| `mixins/bwncr/support.rs` (module `crate::game::bwncr_state`, 352 lines) | `src/support.rs` — the same state, `Mutex<Option<Core>>`, now `host`-driven |
| `about.rs`, `register.rs`, `perform.rs`, `packet.rs`, `embedded_content.rs` | methods of the one `impl Hooks` (no per-hook files) |
| `content/` (`horizon-mod.toml`, `assets/`, `bwncr.hmod`, `target/`) | package root `assets/bwncr/lang/`; one flat `.hmod` |
| `mixins/bwncr/data/bwncr-content.hmod` + `embedded_content.rs` (the AE2 write-out) | **gone**: code and content are one package |
| `compatibility.json`, `rust-toolchain.toml`, `horizon-native.json`-era manifest | **gone**: `[native]` in `horizon-mod.toml` is the pin |
| `tools/{horizon,package,notice,package_content,test_stage,test_template}.py`, `tools/audit/` | moved to the evidence tree; kept: `tools/e2e.sh` |

`src/lib.rs` is the one `#[mod_api::horizon_mod] impl Hooks` and nothing else; `src/support.rs`
holds the glue; `src/runtime.rs` holds every rule and every number, untouched.

`LICENSE-NOTICE.md` was rewritten for this package: the 0.1.0 copy said "the block, item,
model and texture are this campaign's own work" (this mod has none — the three language files
are the only upstream-derived content) and "it silences nothing" (no longer true). It now names
the language files, the fact that both licence files are inside the `.hmod`, and the current
behaviour.

### Helper and module → hook table (every retired injection, mapped)

| Retired injection (pin `1d63e0a5`) | SDK 0.2 | Notes |
|---|---|---|
| `embedded-content` — `content_root` HEAD, `native_data!` + a `.horizon-cache` write | **no home: deleted** | one flat `.hmod` carries the code *and* `assets/`; the write-out existed only because the registry took one file per project |
| `about-to-start` — `server_about_to_start`, hand-rolled `fs::read_to_string`/`fs::write` of `config/bwncr-common.toml`, `log::info!` | `Hooks::register_configs` (push `Config::new("bwncr", ConfigKind::Common, default)`) + `Hooks::config_loading` + `Hooks::config_reloading` | the game writes the default file and hands the text over; the file name is unchanged (`bwncr-common.toml`) |
| `register-commands` — `Vec<NativeCommand>` usages as raw strings | `Hooks::register_commands` — `Vec<mod_api::Command>` (`Command::new` / `Command::op`) | the two argument kinds are typed now: `<sound:text>` (a name holds `:`, so it must be the greedy kind) and `<count:integer>` |
| `perform-command` — `&mut Game`, `&NativeServerPlayer`, the raw `&str` line, `ran: &mut bool` | `Hooks::run_mod_command` — `&mut dyn ServerHost`, `CommandInvocation { literals, arguments }`, `Flow` | `Flow::Cancel` is the old `*ran = true`; feedback moved from `game.native_feedback` to `host.commands().feedback` |
| `client-packet` — `Clientbound::{Sound,SoundEntity,LevelEvent}` + `Game::remote_sound_name`, an **observation substitute** for the missing hook | `Hooks::play_sound` — `PlaySoundEvent { original, sound, starting }` | the real moment, and it can silence; no packet decoding, no `level_particles.rs` id table |
| module `runtime` (`crate::game::bwncr`) | `pub mod runtime` | byte-identical |
| module `state` (`crate::game::bwncr_state`) | `src/support.rs` | the same `static CORE: Mutex<Option<Core>>`: on single player the client's play-sound hook and the server's command share one process |
| `support::decision_for` — `#[expect(dead_code, reason = "the suppression hook is not stamped yet")]` | `support::apply`, called from `play_sound` | the placeholder is gone; the policy is carried out |

Every retired injection has a home except the content write-out, whose *job* — "one file
installs the content and the code" — is now the package format itself. Nothing was deleted
silently.

### Commands: raw line → typed invocation, same readout

The declared usages (levels as in 0.1.0) and the strings are unchanged, so the 0.1.0 e2e
assertions still match:

| Usage | Level |
|---|---|
| `bwncr`, `bwncr status`, `bwncr check`, `bwncr check <sound:text>`, `bwncr listen`, `bwncr heard`, `bwncr heard <count:integer>` | 0 |
| `bwncr silence`, `bwncr silence <sound:text>`, `bwncr allow`, `bwncr allow <sound:text>`, `bwncr reload` | 2 |

`bwncr check` and `bwncr check <sound:text>` are two executable usages of one prefix, not an
optional argument: the port answers the bare form with its own `usage:` line, as 0.1.0 did, and
`[count]`-style syntax is not needed. The readout (`bwncr: silenceWither=…`, `… -> SILENCE
(silenceWither)`, `bwncr: heard k of m: …`) is byte-identical to 0.1.0 — trap 17 of the
brief.

### Gaps (what this package still does not do)

1. **Not verified in game.** `horizon-launcher` is not installed here, so no game carrying this
   package exists (`native-build … --trust-native-code` is the only compile path). The 0.1.0
   transcript in `VALIDATION.md` is historical: it proves the commands, the policy and the
   *packet* feed of the old container, not this package's `play_sound`.
2. **The audible half has no in-game proof.** The decision and the silence line are unit-tested;
   whether the engine asks `play_sound` in a launcher-built game with no audio device is
   untested. `tools/e2e.sh` leaves audio enabled for that reason and says so.
3. **`debugMode` is inert.** Upstream logged every intercepted name; the SDK has no logger for
   a mod (no `log` crate, no `println!` as diagnostics), so the config key is accepted and
   reported, and does nothing. Recorded rather than faked with a chat line per sound.
4. **`/bwncr heard` is server-read.** `play_sound` runs on the client; the feed is the process's
   cell. Single player (one process) works, and a LAN host that also plays works; a *remote*
   client's hears are invisible to the server's command. 0.1.0 had the same shape (its
   `client_packet` cell), now stated plainly.
5. **`global_event_sound` is no longer consulted.** `runtime` keeps it (public, tested) for the
   numeric level events of the old packet route; `play_sound` hands over resolved identifiers,
   so the 1023/1028/1038 table is dead weight kept only because `runtime.rs` is immutable.
6. **Config shape is the port's.** The keys and defaults are upstream's; comments and list
   layout are the port's, and NeoForge's richer TOML (dotted tables, escapes beyond `\"`/`\\`)
   is not read. The file is `config/bwncr-common.toml`, the same path as 0.1.0.
7. **No GUI.** Upstream's config screen and the Mod Menu integration are not carried.
8. **The wither-griefing behaviour the 0.1.0 brief described is impossible at this pin even as
   a separate port** (`FINDINGS.md` §5: the wither's block destruction is a direct
   `MobEvent::BreakBlock`, not an explosion). Unchanged by the migration.

**No upstream defect was found in this migration.** The 0.1.0 adaptation stands and is not a
defect fix: Horizon names carry `minecraft:`, NeoForge's event names do not, and `runtime::decide`
compares without the prefix (accepting both spellings).

### Deviations (deliberate)

1. **The feed's source.** 0.1.0 read the server's sound *packets*; 0.2.0 reads the client
   engine's `play_sound` asks. That is upstream's own moment (its listener is on
   `PlaySoundEvent`), so the feed is more faithful, and it now also sees client-predicted sounds
   the server never sent.
2. **Silencing is at the engine**, client-side, like upstream — not a server command that
   cancels a broadcast.
3. **The config is declared, not read by hand.** The game creates the file when missing
   (`register_configs`), announces every load (`config_loading`) and every on-disk change
   (`config_reloading`) — NeoForge's model, replacing 0.1.0's `server_about_to_start` read and
   its manual `fs::write`.
4. **`/bwncr silence|allow` writes through `ConfigFiles`** (`host.config_files().write`) instead
   of `fs::write`, so the write is atomic and scoped to this mod's own config folder.

### Traps new to this port (each cost a run here)

1. **The brief's `cd ports/bwncr && …` is wrong once a run is forwarded.** `build-slot.sh`
   forwards compile steps to the far box, which already starts in the port
   (`remote-slot.sh` mirrors the caller's directory), so the wrapped `cd` answered `No such
   file or directory` and the lease exited 1 in 2 s. Call `build-slot.sh` **from inside the
   port** and drop the `cd`.
2. **`| tee` hides a red test.** The pipeline exits with `tee`'s status, so the `todo!()` run
   released the slot with `exit 0` while six tests had failed. Put `set -o pipefail` inside
   the wrapped `bash -c`.
3. **`/tmp/opencode` does not exist on the far box.** `tee /tmp/opencode/bwncr-test.log` made a
   green run exit 1 (`No such file or directory`). Log to a **port-relative** path
   (`sdk-test.log`); `pull_port` brings `*.log` back, and the files then move to
   `ports/_shared/evidence/bwncr/`.
4. **`cargo horizon-mod` is on neither forwarded `PATH`.** `build`, `check` and `fits` must run
   with `BUILD_LOCAL=1`; compiles (`test`, `clippy`, `fmt`) forward normally.
5. **`cargo test` writes a `Cargo.lock` in a crate with no registry dependency of its own**, and
   resolves versions *newer* than the SDK's (`libc 0.2.191` vs 0.2.190). `rm -f Cargo.lock`
   immediately before **every** `cargo horizon-mod build`, not only the first.
6. **`play_sound` is `contract = "listen"` yet it can silence.** Silencing is
   `*event.sound = None` on a `&mut Option<SoundPlay>` — there is no `cancel` flag. Reading the
   hook's contract word and stopping there would have kept the 0.1.0 gap.
7. **`starting` is false for a live channel refresh.** Recording every call would duplicate
   names in `/bwncr heard` (a looping sound refreshes); record only `starting`, and silence
   both (a refresh with `None` stops the channel — the doc says so).
8. **The engine has no game at hand.** `play_sound`'s context is `&dyn LoopContext` (side,
   registry names, settings) — no `Host`, no level, no `config_files()`. The switches must come
   from the process-wide cell the config hooks fill; anything else does not compile.
9. **A sound name is not a `word`.** `<sound:word>` stops at `:` and the command would parse
   `minecraft` only; the greedy `text` kind is the one that takes
   `minecraft:entity.wither.spawn`, and it must be the usage's last argument.
10. **Two executable usages of one prefix are allowed, one optional argument is not needed.**
    `bwncr check` + `bwncr check <sound:text>` keeps 0.1.0's bare-form `usage:` reply without
    guessing at `[count]` syntax.
11. **`uses.json` is a textual surface closure, not a call list.** It has **151** entries and
    names handles this mod never calls (`PlayerRef::feed`, `LevelRef::play_sound`,
    `EntityRef::push`) and even `hook:command`, because their identifiers appear in the source.
    Read it that way: 6 hook families (17 `hook:` entries with their fields), 7 `Hooks::`
    methods, 2 `Commands::`, 2 `ConfigFiles::`, 1 capability.
12. **The packer packs the root documents.** `README.md` was rewritten *before* the first build
    and `LICENSE`/`LICENSE-NOTICE.md` sit at the package root, so all three travel inside the
    `.hmod` (12 entries: manifest, `Cargo.toml`, three root documents, three lang files, three
    source files, `uses.json`). No `Cargo.lock`, no `.horizon/`, no `tools/`.
13. **`config_loading` hears every mod's config.** Filter on `event.config.mod_id == "bwncr"`,
    or another port's file would set the switches.
14. **`ConfigFiles` is `#[access(WorldOnly)]` but allowed in the Config phase** by name
    (`access_allowed`: `ModPhase::Config => … operation == "config_files"`). Do not move a
    `config_files()` call into `Setup`/`Registration`; `run_mod_command` runs in `World`, so the
    command path is fine.
15. **A forwarded run rewrites `ports/_shared/evidence/<mod>/` from the far box.** `pull_port`
    rsyncs `$REMOTE_ROOT/ports/_shared/evidence/<mod>/` back with no exclusions, so evidence
    written locally *after* the far box last received it is silently replaced by the stale
    remote copy — this port's evidence `README.md` was, once, and had to be rewritten. Write
    evidence after the job's last forwarded run, then re-read it; a 0-byte `sdk-fmt.log` is the
    same trap seen from the other side (`tee` of a clean run writes nothing, so the log proves
    nothing).

### Verification (SDK package)

Skills: superpowers/using-superpowers, brainstorming, writing-plans, test-driven-development, systematic-debugging, verification-before-completion; BeautifulRust/rust-best-practices, rust-port

| Check | Command | Result |
|---|---|---|
| Engine green with no glue | `cargo test --offline`, `src/lib.rs` = `pub mod runtime;` | **15 passed**, 0 failed |
| Glue red first | the same, with `apply` as `todo!()` | **15 passed, 6 failed** (`evidence/bwncr/sdk-test-red.log`) |
| Tests | `cargo test --offline` | **21 passed**, 0 failed (`sdk-test.log`) |
| Lints | `cargo clippy --all-targets -- -D warnings` | exit 0, **0 warnings** (`sdk-clippy.log`) |
| Formatting | `cargo fmt --check` (not `--all`) | clean (`sdk-fmt.log`, `FMT_EXIT:0`) |
| Package | `rm -f Cargo.lock && cargo horizon-mod build` | `Built ./target/horizon-mod/bwncr.hmod` (`sdk-build.log`) |
| Second build | the same again | **byte-identical**, `cmp` clean (`sdk-build-second.log`) |
| Registry check | `cargo horizon-mod check bwncr.hmod` | `bwncr 0.2.0 (native-mod, format native-1/0b14f8a/e59da90, for 26.3)`, **22,615 bytes**, SHA-256 `1bde8b52…25cec4`, **EXIT 0** (`sdk-check.log`) |
| Fits the pinned build | `cargo horizon-mod fits bwncr.hmod --build nightly` | `0b14f8a  made for`, **EXIT 0** (`sdk-fits.log`) |
| `runtime.rs` untouched | `sha256sum` retired vs `src/` vs `unzip -p bwncr.hmod src/runtime.rs` | `0b300267…f04b48` three times |
| Language files | `cmp` against the retired `.hmod`'s copies | **unchanged**: 1,200 / 1,303 / 1,249 B |
| `uses.json` | `unzip -p bwncr.hmod uses.json` | 151 entries, summarised in `sdk-uses-summary.txt` |
| Fail-capable e2e assertion | `SELFTEST=1 tools/e2e.sh` | `FAIL: selftest: …` + **`EXIT:1`** (`e2e-sdk-selftest.log`) |
| In-game run | — | **not run**: no launcher here (gap 1) |
| Skills gate | `python3 ports/tools/check-skills.py --notes ports/bwncr --strict` | see the report |

### Changelog (0.2.0)

> **First publication.** This package has no earlier published version, so there is no closed
> PR to supersede; the retired `.hnmod` submission was never merged.
>
> **Changed for `api = "0.2"`:** republished as the flat SDK package (launcher ≥ 0.2.70) —
> `horizon-mod.toml` is the only manifest, the mod is one `#[mod_api::horizon_mod] impl Hooks`,
> and the content is at the package root, so one `.hmod` installs the language files and the
> code together. The hooks are now typed methods: the config is declared through
> `register_configs` (the game writes and reloads `config/bwncr-common.toml`), the commands are
> `register_commands` + `run_mod_command` with parsed arguments, and — the substantive change —
> the silencing itself is carried, because the SDK stamps `play_sound` (NeoForge's
> `PlaySoundEvent`) and its sound may be set to nothing. The debug log is not carried (a mod has
> no logger here). `src/runtime.rs` is byte-identical to 0.1.0. Still local-only until the
> maintainer approves publishing (MIT, rank 0).

## Review fixes (2026-11-18) — registry source review #1250

Skills: superpowers/using-superpowers,systematic-debugging,test-driven-development,verification-before-completion; BeautifulRust/rust-best-practices

File: `var/review-all/1250-bwncr.md`. Package **0.2.1**, `bwncr.hmod` 23,766 B, sha256
`216ccb50e043f1ee354915c46777c52ed4ef75d0f7a7a56b0fcc7acaeda1217b`.

1. **`src/support.rs:124`/`:345` public `/bwncr listen` and `/bwncr heard` toggled and read a
   process-global feed filled by the client sound hook, so on an integrated LAN host a guest could
   enable capture and read the host client's sound names.** The capture is now the **local
   client's**: `/bwncr-listen` and `/bwncr-heard [n]` are declared in the client's own command
   tree (`register_client_commands`) and answered by the client `command` hook, which prints with
   `ClientHost::chat_line`; the server tree no longer offers them and `/bwncr status` no longer
   reports the local switch. Pinned by `the_capture_commands_are_the_local_clients_own` (unit) and
   by the in-game phase **4b**: a LAN guest's own toggle records only its own sounds, and the
   host's `/bwncr-heard` shows a sound the guest never heard and never reads it. `cargo test`:
   **22 passed**.

**In-game leg.** `ports/tools/launcher-game.sh run bwncr` → `PASS` + `E2E EXIT:0`
(`ports/_shared/evidence/bwncr-e2e/e2e-launcher.log`); the same command on the package-less
Nightly fails at the first assertion (`…-control.log`, `EXIT:1`). The run's phase **4b** launches a
second client on the same world over LAN: the guest's own `/bwncr-listen` records only its own
sounds, the host's `/bwncr-heard` shows a sound the guest never heard, and the guest's feed never
shows the host's.

## Recut to 7ec3f5b (2026-12-15) — 0.2.2

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices,rust-review,rust-port

Recut-only slice: frozen package **0.2.1, 23,766 B, sha256
`216ccb50e043f1ee354915c46777c52ed4ef75d0f7a7a56b0fcc7acaeda1217b`** @ `0b14f8a`
re-cut at Horizon **`7ec3f5b46c2cd06bff377e8080bffef3e7edff19`** + mixins
`e59da9094f0c2fdda6c627fe9eff22dec6a906f0` (unchanged). New package **0.2.2,
23,764 B, sha256 `adfcda9d5b04160be1526a7dbb6d4b05e512da7918f72363edfa3a058bde8986`**,
12 entries, rebuilt byte-identical x2 forwarded. Evidence:
`ports/_shared/evidence/bwncr/repin-7ec3f5b/`. Slice report:
`var/migration/slice-bwncr-recut7ec3f5b.md`. Registry untouched (main verified
via GitLab API project 89912220: owners `["AdLf0208"]`, kind `native-mod`, only
version 0.2.1 on main, so 0.2.2 was unused; this is an Update, not a first Add).

### Repin audit verdicts (log written before any edit: `repin-audit.log`)

Crosses two retired pins (`0b14f8a` -> `11cd443` not built -> `7ec3f5b`).
Surface census: hooks 749->819->854, handles 1765->1930->2031, types
1647->1834->1934, traits 215->231->244, functions 63->68->70; 0 removals.
**All 164 `uses.json` entries present at `7ec3f5b` with identical hashes**
(including enum-variant subentries). `sdk.json` at `7ec3f5b` lists
`surface.source = "breaking"` (809 changes since `f1bb66f`), intersecting this
port's uses only at `trait:ClientHost`, `trait:Host`, `trait:ServerHost`
(hashes unchanged; additive prelude-method handles) and `type:Command`
(hash unchanged; gained `denied` field at `11cd443`, set to `None` by
`Command::new`/`Command::op` — the only two constructors this port calls,
`src/support.rs:125,134,156`). Enumerated breaking subset touched: **none** —
`entity_inside`, `living_breathe` [air,max], `server_list_ping` address v2,
`Block.scaffolding_collision`/`attachment_direction`,
`GeneralEntityCategory`, `SceneBlock.light`, `SpecialModelPart.item_transform`,
`PoseOp` Rotate, Datapack List/Object: zero hits in `uses.json`. Hooks used
(`play_sound`, `command`, `register_configs`, `config_loading`,
`config_reloading`, `register_commands`, `run_mod_command`,
`register_client_commands` + their `Hooks::` methods) are hash-identical at
all three pins.

**Verdict: runtime carry-over, zero glue adaptations.** `src/` untouched
(`runtime.rs` byte-identical, verify-sdk-package `0b300267c285`). Manifest
flips only: `horizon-mod.toml` version 0.2.1->0.2.2 and `[native] horizon`
`0b14f8a...`->`7ec3f5b...`; `Cargo.toml` version 0.2.1->0.2.2; `README.md`
pin hash; `tools/e2e.sh` SHARED default `horizon-11cd443`->`horizon-7ec3f5b`;
stale `.horizon/sdk` (0b14f8a) deleted and re-fetched at 7ec3f5b. No behaviour
change, no scope growth.

### Coverage re-proven on new bytes (unchanged behaviour)

Full existing scenario (`tools/e2e.sh`, legs stated in the gate log before
running), launcher-built game `native-7ec3f5b-3775573b6c55` (bwncr 0.2.2,
compiling 1 of 1 mod), **PASS + EXIT:0**:

- defaults exact: `bwncr: silenceWither=on silenceTrader=on silenceDragon=on
  silenceLightning=on custom=0 debug=off`;
- all rule families exact: wither spawn/death (prefixed + upper-case),
  llama ambient = silenceTrader, dragon death, thunder, cow ambient ALLOW;
- custom list: `silenceUs += entity.cow.ambient (now 1)` ->
  `SILENCE (silenceUs)` -> `allow` -> `(now 0)` -> ALLOW; config file
  `bwncr-common.toml` carries `silenceWither = true`, `silenceUs = [""]`;
- listen feed: `/bwncr-listen` on, `playsound cow.ambient`,
  `/bwncr-heard 8` contains `minecraft:entity.cow.ambient`, off;
- LAN guest isolation (4b): guest's own `/bwncr-listen` answered in its own
  chat; host-only pig ambient recorded by host, guest heard-line contains no
  pig (1 line, parsed);
- control: unmodified game answers `/bwncr status` with parsed
  `Unknown or incomplete command`, no `bwncr:` line.

Counterfactuals FAIL + EXIT:1 as required: `NEGATIVE=1` (expects ALLOW for
wither spawn, got SILENCE) and `SELFTEST=1` (wrong transcript rejected).
Honest boundary unchanged from the migration notes: the audible half (sound
actually not playing) is not directly observable in the headless harness; the
decision (`/bwncr check`) and the feed are the proof, and `play_sound`
setting `sound = None` is unit-tested (6 support tests). No screenshot (no
rendered output in `--headless`); no visual claim made.

### Ladder at 7ec3f5b (forwarded first; queue named)

Slot status at start: local 5/5 running + 7 waiting, no orphan bwncr lease —
compile steps forwarded (BUILD_LOCAL unset, bare PATH). Bare forwarded
`cargo test` failed EXIT:101 (`.horizon/sdk` absent remotely, exact-step
failure logged in `sdk-test.log`'s first attempt); the forwarded test then
succeeded in one invocation that materialises the SDK via
`cargo horizon-mod build` first: **22 passed** (`sdk-test.log`). Clippy
forwarded 0 warnings, fmt forwarded clean (same seeding shape). Build x2
forwarded byte-identical. `check` forwarded: `bwncr 0.2.2 (native-mod, format
native-1/7ec3f5b.../e59da909..., for 26.3)`, 23764 B, sha as above, EXIT:0.
`fits` forwarded full-hash: `7ec3f5b made for`, EXIT:0. Launcher: forwarded
attempts logged (`launcher-forwarded.log` EXIT:127 relative-path, then
`launcher-build-forwarded2.log` EXIT:7 remote Nightly not 7ec3f5b/no MC
install); scoped-local with
`HORIZON_LAUNCHER_OVERRIDE=ports/_shared/bin/launcher-pinbuilt-7ec3f5b/horizon-launcher`
built `native-7ec3f5b-3775573b6c55` (`launcher-build.log`, override line
present, EXIT:0). E2E legs local under slot lease (absolute GAME export +
remote-Nightly gap above; queue saturated 5/5 at each choice).

### Changelog (0.2.2)

> Recut at Horizon `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` (launcher
> 0.2.109); no behaviour change. All 164 surface entries this mod uses are
> present unchanged at the new pin, and none of the enumerated breaking
> changes (`entity_inside`, `living_breathe`, `server_list_ping`,
> `Block.scaffolding_collision`, `SceneBlock.light`,
> `SpecialModelPart.item_transform`, PoseOp, Datapack) touches this port, so
> `src/` is byte-identical to 0.2.1: only the manifest pin, the version, and
> the README pin line moved. The full in-game scenario (defaults, all five
> sound rules, custom list + config rewrite, client-local listen feed with
> LAN-guest isolation, unmodded control) re-proven on the new bytes, with
> NEGATIVE and SELFTEST counterfactuals failing as required. Supersedes
> 0.2.1 (ours on main; Update).

## Next slice

**Audible-half proof (Migration gap 2).** State an engine-level observable
for "the sound did not play" before asserting it: extend `tools/e2e.sh` with
a paired playsound leg — a silenced name (`entity.wither.spawn`) vs an
allowed name (`entity.cow.ambient`) — asserting the parsed difference in
`ctl state` sound counters (`sounds`/`heard`) between the two, first probing
on the launcher-built game which field actually moves for an allowed sound
(the feed recording alone does not prove silence, since the port records
before silencing). If no state field distinguishes silenced from allowed,
close as `blocked(<symbol>)` naming the missing observable instead of
faking it. Counterfactual: `SELFTEST=1` inverts the expected counter and
must FAIL EXIT:1. Fits the `logic` tier (client `play_sound` moment already
carried); no new half needed.

## Audible-half probe (2026-12-15) — blocked(no-post-hook-sound-counter)

Skills: superpowers/using-superpowers,verification-before-completion; BeautifulRust/rust-best-practices

Evidence-only slice on the published 0.2.2 bytes (23,764 B, sha256
`adfcda9d5b04160be1526a7dbb6d4b05e512da7918f72363edfa3a058bde8986`,
re-measured unchanged at start and end). **No bump**: 0.2.2 is already
published (#2227) and an evidence-only proof is not a version. No code or
harness change. Evidence:
`ports/_shared/evidence/bwncr/audiblehalf-7ec3f5b/` (`probe.log`,
`probe-run.log`, e2e logs). Slice report:
`var/migration/slice-bwncr-audiblehalf.md`.

Migration gap 2 asked for an engine-level observable proving a silenced
sound does not play. The probe gated every sound field first (pin
`7ec3f5b46c2cd06bff377e8080bffef3e7edff19`):

| Field | Source | Allowed cow.ambient | Silenced wither.spawn | Distinguishes? |
|---|---|---|---|---|
| `ctl state` any sound field | `state_value()` agent/mod.rs:553 | absent | absent | no (absent) |
| `ctl status .heard[id]` | `Audio::record_heard` audio.rs:2561 | null→1 | null→1 | **no** (pre-hook) |
| `ctl status .sounds.playing/instances/events/channels/handles/ticking/queued/used` | `SoundEngine::census` sound_engine.rs:1278 | all 0/[] at +2t and +22t | all 0/[] at +2t and +22t | no (never moves) |
| `ctl status .sounds.decoded/decoded_mib` | backend cache audio.rs:3019 | 0 | 0 | no |
| `ctl status .stopped_sounds` | `stop_sounds` audio.rs:3046 | {} | {} | no |
| `ctl status .music` | control.rs:1906 | null | null | no |
| port feed `/bwncr-heard` | `support::about_to_play` | records | records | no (by construction) |

Ordering, from pin source: `record_heard` (audio.rs:2561) runs at audio
entry, **before** `SoundEngine::play_inner` checks `play_sound_allowed`
(sound_engine.rs:1558; hooks.rs:176 dispatches `play_sound`, `None` →
`NotStarted`). So `.heard` increments for silenced sounds exactly as for
allowed ones — confirmed empirically (+1 each). And in the `--headless`
harness route the engine never starts instances at all (`!loaded` →
`NotStarted`; `decoded` stays 0 even for allowed and world-ambient
sounds), so the transient `.sounds.*` census cannot move for either.
Two `--offscreen` probe attempts failed at launch (game exit 2, logged in
`probe-offscreen-run*.log`) and yielded no data; the port's harness route
is `--headless`.

**Verdict: `blocked(no-post-hook-sound-counter)`.** The missing observable
is a cumulative count of engine-started sounds (post-`play_sound_allowed`).
Until the pin exposes one (e.g. a cumulative started counter in
`ctl status`, or `.sounds` census counting starts), no parsed-state
assertion can distinguish silenced from allowed without faking it. The
unit-tested `sound = None` line remains the proof boundary, as recorded
since the migration. This closes gap 2 as blocked, dated 2026-12-15 — not
proven, and not silently dropped.

L1 re-run on the same bytes, same session: full `tools/e2e.sh` PASS +
EXIT:0 (defaults, five families, custom list + config, listen feed, LAN
guest isolation, unmodded control with parsed `Unknown or incomplete
command`); `NEGATIVE=1` FAIL EXIT:1; `SELFTEST=1` FAIL EXIT:1. Forwarded
`check`/`fits` on final bytes EXIT:0 (identical sha). Ladder evidence from
the recut slice (unit 22, clippy, fmt, build ×2) stands on byte-identical
bytes and was not re-run.

## debugMode console log (2026-12-16) — 0.2.3

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,verification-before-completion; BeautifulRust/rust-best-practices

Gate (evidence `ports/_shared/evidence/bwncr/topup-7ec3f5b/`): the tail
Next-slice row above is pin-triggered ("re-probe at the next pin"), and the
campaign pin is still `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` — the exact
pin the audible-half probe measured. Short re-gate at this pin: `record_heard`
(audio.rs:2561) still runs before `play_sound_allowed` (sound_engine.rs:1558,
hooks.rs:180), `SoundEngine::census` (sound_engine.rs:1278) still exposes only
live channels/instances/handles plus the in-use pool counts (`used`, decremented
on stop — not a cumulative started counter), and `ctl status` still builds from
that census (control.rs:1907). Verdict unchanged:
`blocked(no-post-hook-sound-counter)`, so the fallback family ran.

`debugMode` (Migration gap 3) is **carried at this pin**: `Messages::console_log`
(surface `method:Messages::console_log`, absent at `0b14f8a`, present from
`11cd443`) writes a `[bwncr] `-prefixed line to the server console and log. It is
ServerHost-only and World-phase-gated, and `play_sound` runs hostless inside the
sound engine, so the names queue in the process cell (cap 256, newest kept) and
drain one `Info` line per name — `debug: <identifier>` — at `ServerTickEnd`
(`support::drain_debug`, the wstweaks shape). Deviations: lines land at the next
server tick end, not live; a LAN guest client's queue never drains (its process
runs no authoritative tick), same boundary as the heard feed's server read.

Licence MIT rank 0 (`licence-gate` exit 0; `dispatch-gate` exit 0 with "OURS on
main: publish an Update"; `precheck` exit 3 = already-ported continuation).
Manifest already named `7ec3f5b…` at version `0.2.2`, so no recut: bump is
product-only, `0.2.2 -> 0.2.3` (unused: GitLab main `mods/bwncr.toml` heads at
`0.2.1`; no open MR for bwncr). `runtime.rs` byte-identical; the queue lives in
`support.rs` glue. TDD: the new queue test failed first (compile error
`drain_debug_lines` not found, `unit-red.log` EXIT:101), then **23 passed**
(baseline 22 + 1). Package `0.2.3`, 25,105 B, sha256
`9e3142de954f223ff508ca382a650eddb5e605192e6fd211556bf8cd68321a07`, built ×2
byte-identical locally, `check` EXIT:0. Coverage: `debugMode` noise-logging
family moves `blocked(no-mod-logger)` → `tested` (e2e phase 4c: no `[bwncr]
debug:` line while off; after `debugMode=true` + reload, the server log carries
`[bwncr] debug: minecraft:entity.cow.ambient` and
`[bwncr] debug: minecraft:entity.wither.spawn`).

Hosted proof (Tier G, route `ROUTE_DECISION backend=github kind=full` —
Circle token invalid/suspended, quoted at dispatch): `gh-slice.sh` run
`49702833508` on `AdLf0208/bad_wither_no_cookie_reloaded@eb4ae00`
(branch `test/github-actions-bwncr`, push-triggered; `dispatch` itself was
refused by GitHub's secondary rate limit, sparse `gh run list` checks 403,
run resolved from the actions page and watched via `watch-bg`/`await`)
completed **success**: fmt EXIT:0, clippy EXIT:0, unit **23 passed**,
package build EXIT:0, e2e `PASS: defaults, upstream rules, custom list,
config file, debug log lines, the client-local listen feed a guest cannot
read, unmodded control` + `EXIT:0` (phase 4c lines quoted in
`hosted-summary.log`), inverted SELFTEST `FAIL … missing 'bwncr: this line
is not in the chat'` + `EXIT:1`. No `e2e-shots` artifact (headless harness,
no frames; no visual claim). Logs mirrored to
`ports/_shared/evidence/github-actions-probes/bwncr/run-49702833508/`;
`check-slice.py bwncr --strict` and `check-e2e-logs.py bwncr --strict`
(15 logs ok) both exit 0.

### Changelog (0.2.3)

> debugMode is carried: with debugMode on, every intercepted sound name is
> written to the server log as a [bwncr] debug line, drained at the next server
> tick end through Messages console_log (present at this pin, absent at the
> 0.2.0 pin). No behaviour change to the silencing rules, commands or config
> keys; runtime.rs is byte-identical. Supersedes 0.2.2 (ours; Update).

## Config GUI — Options > Mods toggles (2026-12-16) — 0.2.4

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,verification-before-completion; BeautifulRust/rust-best-practices

Gate (evidence `ports/_shared/evidence/bwncr/configgui-7ec3f5b/`): pin unchanged
at `7ec3f5b46c2cd06bff377e8080bffef3e7edff19`, so the sound-counter row stands
as `blocked(no-post-hook-sound-counter)` (short re-quote). Upstream GUI
semantics re-derived from the jar: `BadwitherNoCookieNeoForge` registers
NeoForge's generic `IConfigScreenFactory`/`ConfigurationScreen` over the
`BWNCR_Config` spec (fields silenceWither/silenceTrader/silenceDragon/
silenceLightning/debugMode booleans + silenceUs list). Pin registrar grep-first:
`Registrar::register_setting` + `SettingSpec` (Options > Mods page, the
ModConfigSpec counterpart) exists at this pin; kinds are toggle/choice/range/
colour only — **no list kind**, so `silenceUs` in the GUI is
`blocked(no-list-setting-kind)` precise, the rest is expressible.

Landed: `Hooks::register` declares five toggles with upstream's own label keys
(`bwncr.config.silenceWither` etc., already in the carried lang files). Values
are this client's; the common config file stays the shared policy and the page
only narrows it: `effective()` ANDs each common switch with its GUI toggle
(defaults true×4 / debug false = upstream defaults, so an untouched page —
and `None` before the first client tick — changes nothing). Refresh runs at
client `level_tick_post` (`setting_bool` is ClientHost WorldOnly; `play_sound`
has no host). TDD: overlay test red first (compile EXIT:101), then **24 passed**
(baseline 23 + 1); the 0.2.3 debug-queue test now also sets the GUI overlay on.
Licence MIT rank 0 (licence-gate 0, dispatch-gate 0 "OURS on main — Update",
precheck 3 continuation). Merge state at gate: GitHub `horizon-mods` PR #2474
"Update bwncr 0.2.3" OPEN (`submit/bwncr-0.2.3`); GitLab main still heads at
0.2.1, no open GitLab MR. Bump `0.2.3 -> 0.2.4` (unused on both; appends to
#2474 at publish, orchestrator's step). Package **0.2.4, 27,165 B, sha256
`0c1d1f3b65ac631facf3e194e567e80648b625de676ad148cb5d03982a11b55f`**, built ×2
byte-identical, `check` EXIT:0, `verify-sdk-package` EXIT:0.

Hosted proof (`ROUTE_DECISION backend=github kind=full`, Circle token
invalid/suspended): run `49722153133` on `AdLf0208/bad_wither_no_cookie_reloaded`
@ `6482277` completed **success** — fmt/clippy EXIT:0, unit **24 passed**,
package-build EXIT:0, e2e PASS + `EXIT:0`, inverted SELFTEST FAIL + `EXIT:1`.
Four earlier runs are kept in evidence: two hung on tick-based `ctl wait` /
frame-waiting `ctl ui` behind the paused options screen in `--headless`
(ui_control.rs: `ui`/`click-button` wait for drawn frames; headless draws
none), one failed fast on the mods-list selection, one persisted every toggle
but failed to exit the page. The harness now launches `--offscreen` (frames
draw), bounds every GUI ctl call with `timeout`, selects bwncr via the search
field (lone match auto-selects), and exits via a bounded Done/Back/Esc loop.
Phase 4c readbacks exact: `debug_mode=true` persisted, `silence_wither=false`
then `true` again (`.horizon-mod-data/bwncr/<key>` files), page screenshot
read-opened and matched against the parsed ui dump (Mod Settings page, five
toggles at defaults, sha256 `c1a4e506…17dd` recorded in `vision.log`, PNG
deleted locally per protocol). Phase 4d debug legs green in the same run.
`check-slice --strict`, `check-e2e-logs --strict` (17 logs) and
`check-skills --notes --strict` all exit 0. Coverage: config-GUI family moves
`not ported` → `tested` for the five booleans (phase 4c); `silenceUs` GUI
editing stays `blocked(no-list-setting-kind)` (command/file path tested since
0.1.0).

### Changelog (0.2.4)

> The config screen is carried as an Options > Mods page: five toggles
> (Silence Wither, Silence Trader, Silence Dragon, Silence Lightning, Debug
> Mode) with upstream defaults and labels. This client's toggles narrow the
> common config switches for sounds played here; the file and /bwncr commands
> stay the shared policy, and the custom list remains file/command-only (no
> list setting kind at this pin). No change to the rules or runtime.rs.
> Supersedes 0.2.3 (ours; Update, appends to the open 0.2.3 request).

## Live listen printing (2026-12-16) — 0.2.5

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,verification-before-completion; BeautifulRust/rust-best-practices

Gate (evidence `ports/_shared/evidence/bwncr/listen-7ec3f5b/`): pin unchanged,
sound-counter row stands `blocked(no-post-hook-sound-counter)` short-quoted.
Upstream semantics (FINDINGS §3): `/bwncr listen` toggles a client mode
printing each heard name to chat as it arrives
(`SoundHandler.java:61-67`). Pin grep-first: `ClientHost::chat_line` is
WorldOnly (host/network.rs) — the client `level_tick_post` drain point already
used for the GUI refresh is in phase, so the family is expressible; no blocked
symbol. Merge state at gate: GitHub PR #2474 (0.2.3) MERGED, PR #2500 (0.2.4)
OPEN, GitHub main heads 0.2.3 → bump `0.2.4 -> 0.2.5` unused (append to #2500
at publish, orchestrator's step). Licence MIT rank 0 (licence-gate 0,
dispatch-gate 0, precheck 3).

Landed: while listening, `play_sound` also queues the name (cap 256); the
client tick drain prints `bwncr-listen: <identifier>` per name via `chat_line`,
one tick behind the sound at most. The feed/`/bwncr-heard` behaviour is
unchanged. TDD: live-print test red first (EXIT:101), then **25 passed**
(baseline 24 + 1). Package **0.2.5, 27,578 B, sha256
`aed9faaf8684e1e54f7f43689756385c68dd19c1e1d003e967dfd6188d25f636`**, built ×2
byte-identical, `check` EXIT:0, `verify-sdk-package` EXIT:0, runtime.rs
byte-identical.

Hosted proof (`ROUTE_DECISION backend=github kind=full`): run `49723754652`
@ `ff7e650` completed **success** first try — fmt/clippy EXIT:0, unit **25**,
package-build EXIT:0, e2e PASS + `EXIT:0`: phase 4 now asserts
`bwncr-listen: minecraft:entity.cow.ambient` in chat **before** any
`/bwncr-heard` runs, and no live pig line after listen off (differential);
Options > Mods phase 4c and debug phase 4d legs green in the same run;
inverted SELFTEST FAIL + `EXIT:1`. Settings-page screenshot read-opened and
matched to the parsed ui dump (sha256 `9fe55464…bdf86` in `vision.log`, PNG
deleted per protocol). Coverage: listen family moves `tested (feed only)` →
`tested (live print + feed)`, phase 4.

### Changelog (0.2.5)

> /bwncr-listen now prints each heard sound name to chat as it arrives
> (bwncr-listen: name lines drained at the next client tick), like upstream;
> /bwncr-heard still lists the recent names. No change to rules or runtime.
> Supersedes 0.2.4 (ours; Update).

## Pin-trigger re-probe (2026-12-16) — both symbols absent, audit-close

Skills: superpowers/using-superpowers,verification-before-completion; BeautifulRust/rust-best-practices

Evidence-only slice on the 0.2.5 bytes (27,578 B, sha256
`aed9faaf8684e1e54f7f43689756385c68dd19c1e1d003e967dfd6188d25f636`,
re-measured unchanged at start and end). **No bump, no code or harness
change.** Evidence: `ports/_shared/evidence/bwncr/reprobe-7ec3f5b/`
(gate, merge-state, grep-counter, grep-settingkind logs). Report:
`var/migration/slice-bwncr-reprobe.md`.

Gate: manifest pin re-measured `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` —
the pin has not moved since the 0.2.5 slice, so both trigger rows were
re-gated short with fresh greps instead of re-derived:

1. `blocked(no-post-hook-sound-counter)` stands. `SoundEngine::census`
   (pin sound_engine.rs:1278) still exposes only live state — events/
   instances/playing/handles/ticking/queued plus `used`, the in-use pool
   counts incremented at channel start (1616/1624) and decremented on stop
   (1439/1733), not a cumulative started total. `Audio::census`
   (audio.rs:3019) adds only channels/decoded. `ctl status` (control.rs:1907,
   1958-1959) still builds `sounds` from that census and `heard` from the
   pre-hook `record_heard` map (audio.rs:2561, before
   `play_sound_allowed` at sound_engine.rs:1558). A pin-wide search for
   started/cumulative sound counters in horizon-client-render + horizon-client
   returns nothing. No invented counter.
2. `blocked(no-list-setting-kind)` stands. `SettingKind`
   (horizon-mod-vocab/content/mod_settings.rs:12-41, identical in the SDK
   tree and the pin checkout) is still Toggle/Choice/Range/Color only;
   `SettingValue` (47-56) mirrors it; `SettingSpec` builders are
   toggle/choice/range/color (153/158/169/187) — no text or list kind for a
   `silenceUs` editor. The command/file path remains the tested surface.

Licence MIT rank 0 (licence-gate 0, dispatch-gate 0). Merge state: GitHub PR
#2474 (0.2.3) MERGED, PR #2500 now titled "Update bwncr 0.2.5" OPEN,
GitHub main heads 0.2.3 — registry untouched by this slice.

Standing legs on the unchanged bytes: hosted run `49723754652` (0.2.5,
conclusion success — fmt/clippy EXIT:0, unit 25 passed, package-build
EXIT:0, e2e PASS + `EXIT:0` incl. live-listen/Options/debug phases,
inverted SELFTEST `EXIT:1`) stands as the current-bytes proof and was not
re-run. Local gates on final bytes: `check-slice --strict`,
`check-e2e-logs --strict`, `check-skills --notes --strict` and
`verify-sdk-package` all exit 0 (see cleanup.log). The old Gaps level-event
naming line is superseded by `play_sound`'s resolved identifiers (recorded
at the migration); no user-facing gap remains there.

**Queue exhausted at pin `7ec3f5b`.** Every jar family is now either tested
in game or closed `blocked(<symbol>)` above (sound counter, list setting
kind) or documented-impossible (wither-griefing premise, FINDINGS §5).

## Next slice

**Re-probe at the next pin for both blocked symbols** (gap lines:
`blocked(no-post-hook-sound-counter)` and `blocked(no-list-setting-kind)`
above). Before other work at a new pin: (1) grep `SoundEngine::census` /
`ctl status` builder for a cumulative started-sound field — assertion if
present: silenced `entity.wither.spawn` counter unchanged exact vs allowed
`entity.cow.ambient` counter +1 exact, `SELFTEST=1` inverting FAIL EXIT:1
naming observed counters; (2) grep `SettingKind` for a text/list variant —
assertion if present: Options > Mods shows a silenceUs editor, setting a
name there persists and `/bwncr check` silences it exact. If the next pin
moves neither symbol, close both short again. Fits `logic` tier; no new
half needed.

## Top-up queue re-gate (2026-12-16) — both symbols absent at pin and tip, audit-close

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

Gate (evidence `ports/_shared/evidence/bwncr/topupqueue-7ec3f5b/`): the tail
`## Next slice` row (notes.md:982-994) is pin-triggered for both blocked symbols,
so it was re-gated short. Licence MIT rank 0: `licence-gate` exit 0
(`bwncr: MIT  status=ported -> dispatchable`), `dispatch-gate` exit 0 (actual
output `OURS on main (status=ported): publish an Update, never an Add`),
`precheck` exit 3 (already-ported continuation). Manifest re-measured
`0.2.5` at `7ec3f5b46c2cd06bff377e8080bffef3e7edff19`; delivered
`bwncr.hmod` 27,578 B sha256
`aed9faaf8684e1e54f7f43689756385c68dd19c1e1d003e967dfd6188d25f636`.
Merge state checked before any action: PR #2500 "Update bwncr 0.2.5" MERGED
2026-12-16T05:30:44Z (#2474 and #2227 also merged), registry `mods/bwncr.toml`
on main heads `0.2.5` (owners `["AdLf0208"]`, kind `native-mod`), no open PR;
next version `0.2.6` unused. Author repo
`AdLf0208/bad_wither_no_cookie_reloaded` main `d98ba2b…` (tag `bwncr-0.2.5`),
`test/github-actions-bwncr` `dbe8fc4…` carrying `.circleci/config.yml` +
`.github/workflows/test-pipeline.yml` + README/RECEIPT/notes (no file named
CONTENT exists; the registry entry is the content listing). GitHub API was
403 rate-limited during the read; git protocol answered instead and the core
merge state had been read first.

**Probe at the campaign pin (`7ec3f5b`), fresh greps:** (1)
`SoundEngine::census` (sound_engine.rs:1278) still exposes only
events/instances/playing/handles/ticking/queued/`used` (in-use pool counts,
decremented on stop) — no cumulative started-sound counter; `Audio::census`
(audio.rs:3019) adds only channels/decoded; `record_heard` (audio.rs:2561) still
runs at audio entry, before `play_sound_allowed` (sound_engine.rs:1558,
hooks.rs:180). (2) `SettingKind` (SDK mod_settings.rs:12-41) is still
Toggle/Choice/Range/Color; `SettingValue` mirrors it; builders are
toggle/choice/range/color (153/158/169/187) — no text or list kind.

**Advisory tip probe, NOT a repin** (`ports/tools/check-pin-updates.py`: 1221
commits ahead; sparse clone of `4e51d283a1e00a90c6ae05139a090739ef3a5520`,
2026-12-16 18:54): the same two absences hold at the tip — `census`
(sound_engine.rs:1285) has the identical field set, `record_heard`
(audio.rs:3302) still precedes `play_sound_allowed` (hooks.rs:180, called at
sound_engine.rs:1590), and `SettingKind` is still Toggle/Choice/Range/Color
with the same four builders. So a repin today would unblock neither row.

Verdict: both rows stay `blocked(no-post-hook-sound-counter)` and
`blocked(no-list-setting-kind)`. **No product change → no bump** (0.2.5 keeps
its bytes) and **no new hosted dispatch**: the standing hosted proof on these
unchanged bytes is run `49723754652` (`ROUTE_DECISION backend=github kind=full`,
`verdict.txt` `EXIT:0` + inverted SELFTEST `EXIT:1`, PASS line naming the
Options > Mods toggles, live listen prints, debug log lines, the client-local
listen feed and the unmodded control). A dry-run route today prints
`ROUTE_BACKEND=github`, `ROUTE_KIND=full`, `ROUTE_RATIONALE=github primary
(pipeline order: 1 GitHub Actions, 2 Cloudflare Builds, 3 CircleCI; GH core
80%)`. `verify-sdk-package` 1/1 exit 0; its tests row reads the canonical
`sdk-test.log` (22 passed), which predates the 0.2.4/0.2.5 test additions (the
source has 25 = 15 runtime + 10 support, and the hosted 0.2.5 unit leg passed
25) — recorded, not silently changed, since regenerating it is a product
slice's hosted step, not an audit-close's.

Visual: headless (evidence-only audit-close: no e2e leg runs in this slice, so no renderer output exists to capture; the standing 0.2.5 hosted proof already covered the Options > Mods page and its PNG was deleted), no frames, no visual claim

CI: backend=github (ROUTE_DECISION backend=github kind=full; dry-run route at gate: GH primary, GH core 80%; no new run dispatched on the unchanged 0.2.5 bytes — standing hosted run 49723754652 is the current-bytes proof); single backend: no other backend tried

## Next slice

**Hold both rows at the pin trigger; nothing is workable at `7ec3f5b`.** Gap
lines: `blocked(no-post-hook-sound-counter)` and
`blocked(no-list-setting-kind)`. The advisory tip probe
(`4e51d283a1e0…`) found neither symbol moved either, so re-probe only when a
new pin is adopted. If a cumulative started-sound counter appears: paired
leg, silenced `entity.wither.spawn` counter unchanged exact vs allowed
`entity.cow.ambient` counter +1 exact through `ctl status`, with
`SELFTEST=1` inverting to FAIL `EXIT:1` naming the observed counters. If a
text/list `SettingKind` appears: Options > Mods shows a `silenceUs` editor,
a name set there persists and `/bwncr check` silences it exact. Fits
`logic` tier; no new half needed.

## Top-up re-gate (2026-12-19) — both symbols absent, audit-close

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

Gate (evidence `ports/_shared/evidence/bwncr/topup-2026-12-19/`): the tail
`## Next slice` row is pin-triggered for both blocked symbols and the campaign
pin is still `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` (manifest re-measured),
so both rows were re-gated short with fresh greps.

- Licence MIT rank 0: `licence-gate` exit 0 (`bwncr: MIT  status=ported ->
  dispatchable`), `dispatch-gate` exit 0 (`OURS on main (status=ported):
  publish an Update, never an Add`), `precheck` exit 3 (already ported -
  continuation).
- Merge state checked before any action: `horizon-rust/horizon-mods` main
  `mods/bwncr.toml` blob `b70a43ca…` heads `0.2.5` (sha256 `aed9faaf…`,
  owners `["AdLf0208"]`, kind `native-mod`), and no open PR carries the id
  (`gh pr list --search bwncr` -> `[]`). `0.2.6` is unused and not used
  (evidence-only).
- Delivered `bwncr.hmod` 27,578 B sha256
  `aed9faaf8684e1e54f7f43689756385c68dd19c1e1d003e967dfd6188d25f636`;
  manifest and `Cargo.toml` 0.2.5.
- Carried jar census re-derived: `bwncr-neoforge-1.21.1-3.20.4.jar` 28,573 B
  sha256 `5ad29f32…`, 25 files, 9 classes, 3 lang files (1,200/1,303/1,249 B).

| gap row | fresh measurement at `7ec3f5b` | verdict |
|---|---|---|
| `blocked(no-post-hook-sound-counter)` | `SoundEngine::census` (sound_engine.rs:1278-1298) still exposes only events/instances/playing/handles/ticking/queued/`used`; `Audio::census` (audio.rs:3019) adds channels/decoded; `ctl status` (control.rs:1907, 1958-1959) builds `sounds` from that census and `heard` from `record_heard` (audio.rs:2561), which still runs before `play_sound_allowed` (sound_engine.rs:1558 -> sound_engine/hooks.rs:180); a started/cumulative counter search finds nothing | still `blocked(no-post-hook-sound-counter)` |
| `blocked(no-list-setting-kind)` | `SettingKind` (mod_settings.rs:12-41) is Toggle/Choice/Range/Color; `SettingValue` (47-56) mirrors it; builders toggle/choice/range/color (153/158/169/187); no text or list kind; the port's `.horizon/sdk` copy is identical | still `blocked(no-list-setting-kind)` |

No surface landed, so there is no new unit test, no red product run and no
in-game assertion to add: the two conditional legs the brief reserves (paired
sound counter; `silenceUs` editor) have no symbol to bind to. Coverage is
unchanged.

### Hosted proof (Tier G)

- First run `50419368339` (`ROUTE_DECISION backend=groundbox kind=full
  runner_label=groundbox-2vcpu-ubuntu-2404`): ladder success (fmt/clippy/unit
  25 passed/package x2 identical/check/fits all `EXIT:0`), e2e default `PASS` +
  `EXIT:0`, inverted SELFTEST `FAIL …` + `EXIT:1` — but the e2e job was red
  because the harness's selftest FAIL line lacked the `(selftest, must fail)`
  marker the workflow reads, so it retried three times and gave up.
  **Harness-only fix** (`tools/` is not packed in the package): the marker
  appended to the selftest assertion's reason; `bash -n` clean; the SELFTEST
  branch re-checked without a game (`FAIL: selftest (selftest, must fail):
  missing 'bwncr: this line is not in the chat'` + `EXIT:1`).
- Green run `50421511648` (`ROUTE_DECISION backend=github kind=full
  runner_label=ubuntu-24.04`): ladder success — fmt `EXIT:0`, clippy `EXIT:0`
  (0 warnings), unit `25 passed; 0 failed`, package `BUILD_CMP=identical`
  (`aed9faaf…` both builds), `CHECK_EXIT=0`, `FITS_EXIT=0`; e2e default
  `PASS: defaults, upstream rules, custom list, config file, Options > Mods
  toggles, live listen prints, debug log lines, the client-local listen feed a
  guest cannot read, unmodded control` + `EXIT:0`; inverted SELFTEST
  `FAIL: selftest (selftest, must fail): missing 'bwncr: this line is not in
  the chat'` + `EXIT:1`.
- `gh-slice.sh mirror` redeployed the same 27,578 B `aed9faaf…` package
  (`PACKAGE_DEPLOYED`). The frame was exported as `e2e-shots-50421511648`; the
  mirror's download failed silently, so it was fetched by hand, read-open
  against the parsed ui dump (Options > Mods page: five toggles at defaults,
  Done; match), and deleted. Mirror logs:
  `ports/_shared/evidence/github-actions-probes/bwncr/run-50421511648/`
  (first run: `run-50419368339/`).

Visual: screenshots read-open 1 frame(s), sha256 49263c3ab705daba74550b5d365bf9fa4d60b2d9310882f564ad71227532cc91, verdict recorded, PNGs deleted
CI: backend=github (ROUTE_DECISION backend=github kind=full run=50421511648); first tried groundbox -> failed: e2e job red on missing '(selftest, must fail)' marker (run 50419368339); circle unavailable (token invalid/suspended); fallback github

No bump: 0.2.5 keeps its bytes (the hosted proof was renewed on them and the
package rebuilt byte-identically). README is packed, so its drift waits for
the next version bump.

## Top-up re-gate (2026-12-21) — both symbols absent at pin and tip, audit-close

Skills: superpowers/using-superpowers,writing-plans,verification-before-completion (test-driven-development and systematic-debugging loaded; no surface and no failure triggered them); BeautifulRust/rust-best-practices,rust-review (rust-port not needed: no translation)

Gate (evidence `ports/_shared/evidence/bwncr/topup-2026-12-21/`): the tail
`## Next slice` row is pin-triggered for both blocked symbols and the campaign
pin is still `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` (manifest and pin
checkout HEAD re-measured), so both rows were re-gated short with fresh greps;
no code, harness or package byte changed.

- Licence MIT rank 0: `licence-gate` exit 0 (`bwncr: MIT  status=ported -> dispatchable`), `dispatch-gate` exit 0 (`OURS on main (status=ported): publish an Update, never an Add`), `precheck` exit 3 (already ported - continuation).
- Merge state checked before any action: `horizon-rust/horizon-mods` main `mods/bwncr.toml` blob `b70a43ca347988baa3e1033fd429376568c9b176` (9,387 B) heads `0.2.5` (sha256 `aed9faaf…`, owners `["AdLf0208"]`, kind `native-mod`); no open PR carries the id (`gh pr list --state open --search bwncr` -> empty). `0.2.6` is unused and not used (evidence-only).
- Delivered `bwncr.hmod` 27,578 B sha256 `aed9faaf8684e1e54f7f43689756385c68dd19c1e1d003e967dfd6188d25f636` (inside: version 0.2.5); manifest and `Cargo.toml` 0.2.5; `[native] horizon = 7ec3f5b…`, mixins `e59da909…`.
- Carried jar census re-derived: `bwncr-neoforge-1.21.1-3.20.4.jar` 28,573 B sha256 `5ad29f3287e9c6f5b20638f051597918657886a0cdbc5123cf20505210584ac4`, 25 files, 9 classes, 3 lang files (1,200/1,303/1,249 B).
- Harness pre-check (owner screenshot ruling): `tools/e2e.sh` launches `--offscreen` (line 162) and already captures `ctl screenshot "$SHOT_DIR/bwncr-options-mods.png"` (lines 274-277) in the same default leg; nothing to add.

| gap row | fresh measurement at `7ec3f5b` | verdict |
|---|---|---|
| `blocked(no-post-hook-sound-counter)` | `SoundEngine::census` (sound_engine.rs:1278-1298) still exposes only events/instances/playing/handles/ticking/queued/`used` (in-use pool counts: +1 at start 1624, −1 on stop 1439/1733); `Audio::census` (audio.rs:3020) adds channels/decoded only; `ctl status` (game/runtime/control.rs:1907 `sounds` = audio.census, 1958 `heard` = audio.heard, 1959 `stopped_sounds`) confirms; `record_heard` (audio.rs:2561, called at 2664 etc.) still runs before `play_sound_allowed` (sound_engine.rs:1558 -> sound_engine/hooks.rs:180); a started/cumulative counter search in horizon-client-render + horizon-client finds nothing | still `blocked(no-post-hook-sound-counter)` |
| `blocked(no-list-setting-kind)` | `SettingKind` (horizon-mod-vocab/content/mod_settings.rs:12-41) is Toggle/Choice/Range/Color; `SettingValue` (47-56) mirrors it; builders toggle/choice/range/color (153/158/169/187); no text or list kind; the port's `.horizon/sdk` copy is identical | still `blocked(no-list-setting-kind)` |

No surface landed, so there is no new unit test, no red product run and no
in-game assertion to add: the two conditional legs the brief reserves (paired
sound counter; `silenceUs` editor) have no symbol to bind to. Coverage is
unchanged.

### Advisory tip probe (NOT a repin)

`check-pin-updates.py` at the gate: pin `7ec3f5b46c2c`, latest `1284b03bed88`
(1,819 commits ahead; the campaign pin is not moved by this slice). The current
tip `38700e090f5d41d610182105102e805524684e30` was read for the three files
only (raw fetch into `/tmp/opencode/bwncr-tipprobe-20261221/`, `tip-probe.log`):
`census` (sound_engine.rs:1275) has the identical field set, `record_heard`
(audio.rs:3388) still precedes `play_sound_allowed` (sound_engine.rs:1587), and
`SettingKind` is still Toggle/Choice/Range/Color with the same four builders.
A repin today would unblock neither row.

### Hosted proof (Tier G)

- No new run dispatched: no product byte changed, and the standing hosted proof
  on the identical delivered bytes is run `50421511648`
  (`ROUTE_DECISION backend=github kind=full`): ladder success (fmt/clippy
  `EXIT:0`, unit 25 passed, package x2 identical, CHECK_EXIT=0, FITS_EXIT=0),
  e2e `PASS` + `EXIT:0`, inverted SELFTEST `EXIT:1`; `mirror` redeployed the
  same 27,578 B `aed9faaf…` package (`PACKAGE_DEPLOYED`), and the Options > Mods
  frame was read-open, matched to the parsed ui dump (sha256
  `49263c3ab705daba74550b5d365bf9fa4d60b2d9310882f564ad71227532cc91`) and
  deleted.
- Dry-run route at this gate (`route-dry-run.log`): `ROUTE_BACKEND=github`,
  `ROUTE_KIND=full`, `ROUTE_RUNNER_LABEL=ubuntu-24.04`; rationale `GH queued:
  GH unavailable: circuit-open: queue-stalled … GH queued backlog 49 >= 20;
  Cloudflare ineligible (platform boundary) … Sengi unavailable
  (credits-exhausted) … Groundbox unavailable (quota-exhausted) … CircleCI
  token invalid/suspended`; `GH_CORE_PCT=87`, `GH_ACTIVE_JOBS=13`. A fresh
  dispatch would only queue behind 49 runs for bytes already proven.

Visual: headless (evidence-only audit-close: no in-game leg ran in this slice; the standing hosted proof run 50421511648 on the unchanged bytes already covers the in-game legs), no frames, no visual claim

CI: backend=github (ROUTE_DECISION backend=github kind=full; dry-run route at gate 2026-12-21: ROUTE_BACKEND=github ROUTE_KIND=full, GH core 87%, GH queued backlog 49, circuit-open; no new run dispatched on the unchanged 0.2.5 bytes — standing hosted proof run 50421511648); single backend: no other backend tried

No bump: 0.2.5 keeps its bytes. README drift stays recorded (it is packed in
the `.hmod`), waiting for the next version bump.

## Re-cut to `ee172b7` / 26.4.1 and pin-trigger re-probe (2026-12-25) — 0.2.6

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

Gate (evidence `ports/_shared/evidence/bwncr/recut-ee172b7/gate-probe.log`): the tail
`## Next slice` row is pin-triggered for both blocked symbols, and the campaign pin moved
to Horizon **`ee172b7b26ebc080a62d0914363e5e3c4de68c84`** + mixins
`4b21053b491513f3991272cca1898e39889de06c`, launcher `0.2.123`, game **26.4.1**, so the
pin trigger fired and the frozen `7ec3f5b`/26.3 package was re-cut before any compile.

- Licence MIT rank 0: `licence-gate.py` exit 0 (`bwncr: MIT  status=ported ->
  dispatchable`), `dispatch-gate.py` exit 0 (`OURS on main (status=ported): publish
  an Update, never an Add`), `precheck-mod.py` exit 3 (already-ported continuation).
- Merge state checked before any action: `horizon-rust/horizon-mods` main
  `mods/bwncr.toml` blob `b70a43ca347988baa3e1033fd429376568c9b176` (9,387 B)
  heads `0.2.5` (sha256 `aed9faaf…`, owners `["AdLf0208"]`, kind `native-mod`);
  `gh pr list -R horizon-rust/horizon-mods --state open --search bwncr` -> `[]`.
  `0.2.6` was unused and is spent on this re-cut.
- Delivered 0.2.5 package re-measured `27,578` B sha256
  `aed9faaf8684e1e54f7f43689756385c68dd19c1e1d003e967dfd6188d25f636`;
  manifest and `Cargo.toml` 0.2.5, `[native] game = "26.3"`.
- Harness pre-check (owner screenshot ruling): `tools/e2e.sh` launches `--offscreen`
  (line 162) and captures `ctl screenshot "$SHOT_DIR/bwncr-options-mods.png"` in the
  same default e2e leg (lines 274-277); nothing to add.

| gap row | fresh measurement at `ee172b7` | verdict |
|---|---|---|
| `blocked(no-post-hook-sound-counter)` | `SoundEngine::census` (`horizon-client-render/src/sound_engine.rs:1274-1294`) still exposes only `events`/`instances`/`playing`/`handles`/`ticking`/`queued`/`used` (in-use pool counts, not cumulative starts); `Audio::census` (`audio.rs:3965-3978`) adds `channels`/`decoded`/`decoded_mib`; `ctl status` (`horizon-client/src/game/runtime/control.rs:2223,2274-2275`) still builds `sounds` from `audio.census()` and `heard` from `audio.heard`, and `record_heard` (`audio.rs:3490`, called at 3611/3639/3703/3757/3821/3895) still runs before `play_sound_allowed` (`sound_engine.rs:1586` -> `sound_engine/hooks.rs:183`); a started/cumulative counter search across `horizon-client-render` + `horizon-client/src/game/runtime` returns 0 hits | still `blocked(no-post-hook-sound-counter)` |
| `blocked(no-list-setting-kind)` | `SettingKind` (`ports/_shared/sdk/ee172b7/crates/horizon-mod-vocab/src/content/mod_settings.rs:12-41`) is still Toggle/Choice/Range/Color; `SettingValue` (47-56) mirrors it; builders are `toggle`/`choice`/`range`/`color` (197/202/213/231 and 425/433/445/459) — no text or list kind | still `blocked(no-list-setting-kind)` |

No conditional leg the brief reserves (paired started-sound counter; `silenceUs` editor)
has a symbol to bind to. **Re-cut is the product change**: the pinned package identity
makes every `7ec3f5b` package unbuildable at `ee172b7`, so `0.2.5 -> 0.2.6` restores
buildability at 26.4.1 and re-proves every shipped family on the new bytes.

### Re-cut (`bash ports/tools/repin-port.sh bwncr --bump patch --apply`, exit 0)

- `horizon-mod.toml`: `version` `0.2.5 -> 0.2.6`, `[native] game` `26.3 -> 26.4.1`,
  `horizon` `7ec3f5b… -> ee172b7b26ebc080a62d0914363e5e3c4de68c84`, `mixins`
  `e59da909… -> 4b21053b491513f3991272cca1898e39889de06c`.
- `Cargo.toml` `0.2.5 -> 0.2.6` and its pin comment `26.3 -> 26.4.1`; `README.md` pin
  paragraph; `tools/e2e.sh` `SHARED` -> `ports/_shared/bin/horizon-ee172b7` and `RES`
  default -> prepared 26.4.1 resources.
- `.horizon/sdk/` staged from `ports/_shared/sdk/ee172b7/` (`build = ee172b7…`).
- `src/` **byte-identical to 0.2.5**: `runtime.rs` `0b300267c285`; zero hits for the
  `ee172b7` breaking-surface ids (`use_animation`, `Registrar::*_capability*`,
  `ScreenSlot`, `BlockProviderOf`/`EntityProviderOf`/`ItemProviderOf`/`LivingHealEvent`,
  `BlockCapabilityDiscovery`), so no glue adaptation was needed.

### Hosted proof (Tier G primary, `ports/tools/gh-slice.sh`)

`prepare` pushed `6ab8508130ec3c34a1eae8170afb93e2666acbd2` to
`AdLf0208/bad_wither_no_cookie_reloaded@test/github-actions-bwncr`. Explicit
`dispatch` was refused by queue admission (`GH queued backlog 22 >= 20`; Sengi
circuit-open, Groundbox quota-exhausted, Circle token invalid); the push-triggered
twin **51675983749** (`ROUTE_DECISION backend=github kind=full
runner_label=ubuntu-24.04`, conclusion `success`, `JOBS ladder=success e2e=success`)
is the delivery run. Logs mirrored to
`ports/_shared/evidence/github-actions-probes/bwncr/run-51675983749/`:

- `fmt.log EXIT:0`; `clippy.log EXIT:0` (0 warnings); `unit.log` **25 passed, 0 failed,
  EXIT:0**.
- Package built twice byte-identical: `BUILD_CMP=identical`, **27,610 B**, sha256
  `bf4f447feff889c6c3b7cc9452c3139d4fd831d5bfb205a9e0c4efd0b85e7129`;
  `package-check.log` `bwncr 0.2.6 (native-mod, format
  native-1/ee172b7…/4b21053b…, for 26.4.1)` `CHECK_EXIT:0`; `package-fits.log`
  `ee172b7  made for` `FITS_EXIT:0`; `PACKAGE_DEPLOYED` to `ports/bwncr/bwncr.hmod`.
- Default e2e `e2e-transcript.log`: `PASS: defaults, upstream rules, custom list,
  config file, Options > Mods toggles, live listen prints, debug log lines, the
  client-local listen feed a guest cannot read, unmodded control` + `EXIT:0`.
- Inverted `e2e-selftest.log`: `FAIL: selftest (selftest, must fail): missing 'bwncr:
  this line is not in the chat'` + `EXIT:1`.
- `SHOT_GATE=PASS frames=1`; `verify-sdk-package.py bwncr` 1/1 exit 0.

### Coverage (0.2.6 on `ee172b7` / 26.4.1)

| jar family | status | proof |
|---|---|---|
| five upstream sound rules + `silenceUs` custom list | tested | e2e phases 1–3 (`/bwncr check`, config rewrite) |
| `/bwncr` command set + config file | tested | e2e phases 1–3, unmodded control phase 5 |
| `debugMode` server console log | tested | e2e phase 4d (`[bwncr] debug:` lines) |
| Options > Mods toggles (5 booleans) | tested | e2e phase 4c + read-open frame |
| `/bwncr-listen` live chat prints + `/bwncr-heard` feed + LAN guest isolation | tested | e2e phases 4, 4b |
| audible half (engine-started sound counter) | blocked(`no-post-hook-sound-counter`) | re-probed above at `ee172b7`; unit-tested `sound = None` boundary |
| `silenceUs` GUI editor | blocked(`no-list-setting-kind`) | re-probed above at `ee172b7`; file/command path tested |
| wither block-griefing (brief premise) | not ported | jar has no block/damage code (`FINDINGS.md` §5) |

### Changelog (0.2.6)

> Re-cut at Horizon `ee172b7b26ebc080a62d0914363e5e3c4de68c84` + mixins
> `4b21053b491513f3991272cca1898e39889de06c`, launcher `0.2.123`, game **26.4.1**.
> No behaviour change: `src/` is byte-identical to 0.2.5 and none of
> the breaking surface ids touches this port; only the manifest pin, version, README and
> harness defaults moved. Both pin-triggered blocked rows (`no-post-hook-sound-counter`,
> `no-list-setting-kind`) were re-probed at `ee172b7` and remain absent. Full in-game
> scenario re-proven on hosted run 51675983749 (25 unit tests, package x2 identical,
> PASS + `EXIT:0`, inverted SELFTEST `EXIT:1`, 1 frame read-open). Supersedes 0.2.5
> (ours on main; Update).

Visual: screenshots read-open 1 frame(s), sha256 280b8cd1647f5a9ab1eb306c1ac8c5d3d4053ded13323c90830ccf41c52361b4, verdict recorded, PNGs deleted
CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04 run=51675983749); single backend: no other backend tried (explicit dispatch refused by queue backlog 22 >= 20; push-triggered twin ran on github)

## Next slice

**Hold both rows at the pin trigger; nothing is workable at `ee172b7`.** Gap lines:
`blocked(no-post-hook-sound-counter)` and `blocked(no-list-setting-kind)` above, both
re-probed with exact cites at `ee172b7` on 2026-12-25. Re-probe only when a new pin is
adopted. If a cumulative started-sound counter appears: paired leg, silenced
`entity.wither.spawn` counter unchanged exact vs allowed `entity.cow.ambient` counter +1
exact through `ctl status`, with `SELFTEST=1` inverting to FAIL `EXIT:1` naming the
observed counters. If a text/list `SettingKind` appears: Options > Mods shows a
`silenceUs` editor, a name set there persists and `/bwncr check` silences it exact.
Fits `logic` tier; no new half needed.
