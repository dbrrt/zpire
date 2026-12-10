---
description: "Tasks for Server and Authority"
---

# Tasks: Server and Authority

**Input**: Design documents from `/specs/001-server-ca/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/server.md, quickstart.md, `.specify/memory/constitution.md`

**Tests**: Required. `plan.md` sets the command to `zig build test`. The constitution (Product) requires a test that starts the processes a claimed behavior needs. Tests are `test` blocks in the `src/` files below. There is no `tests/` tree. Write the failing test tasks in a phase before that phase's implementation tasks.

**Organization**: Tasks are grouped by user story. This wave is `zpire-server` only. Later waves are out of scope, including join tokens, registration entries, agent attestation, JWT signing, TCP, and SPIRE's private gRPC API.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: User story from `spec.md` (`US1`–`US4`)
- Setup, Foundational, and Polish tasks have no story label

## Path Conventions

Repository root, from `plan.md`:

```text
build.zig
build.zig.zon
src/server_main.zig
src/config.zig
src/id.zig
src/asn1.zig
src/x509.zig
src/bundle.zig
src/store.zig
src/operator.zig
```

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Zig 0.16.0 package with the `zpire-server` executable and no dependencies

- [ ] T001 [P] Create `build.zig.zon` at the repository root with package version `0.0.0`, minimum Zig `0.16.0`, and an empty dependency set (`specs/001-server-ca/plan.md` Technical Context, `specs/001-server-ca/research.md` Decision: Zig 0.16.0 and no dependencies)
- [ ] T002 [P] Create `build.zig` at the repository root that builds the native executable `zpire-server` from `src/server_main.zig`, installs it, and registers `zig build test` over that root. Pass the compiled executable path to tests as the `std.Build` option `zpire_server`. Do not add a freestanding or wasm target and do not link a C library (`specs/001-server-ca/plan.md` Project Structure)
- [ ] T003 [P] Create compilable Zig sources `src/server_main.zig`, `src/config.zig`, `src/id.zig`, `src/asn1.zig`, `src/x509.zig`, `src/bundle.zig`, `src/store.zig`, and `src/operator.zig` with no behavior yet (`specs/001-server-ca/plan.md` Source Code)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Exit contract, trust-domain checks, strict config reader, and the DER writer. No user story's `run` server starts until this phase is complete.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete

- [ ] T004 [P] Add failing `test` blocks in `src/id.zig` for the accept and reject cases of `data-model.md` `Trust domain.Host` and `data-model.md` `Trust domain.SPIFFE ID of the authority` (`specs/001-server-ca/spec.md` User Story 3 scenario 2 and Edge Cases). The tests call `parseTrustDomain` before that function exists
- [ ] T005 [P] Add failing `test` blocks in `src/config.zig` that call `loadText` for the sample block, the defaults, and every rejection in `specs/001-server-ca/contracts/server.md` Config, including a `plugins` block, `bind_address`, `bind_port`, an unknown key, a bad duration, a missing `data_dir` or `trust_domain`, and `ca_key_type` other than `ec-p256`
- [ ] T006 [P] Implement the DER writer in `src/asn1.zig` for the constructs used by the authority profile in `specs/001-server-ca/contracts/server.md` Authority certificate. Do not issue a certificate in this task
- [ ] T007 [P] Implement the success and failure exits in `src/server_main.zig`: exit 0 prints no `zpire-server:` line; exit 1 prints exactly one `zpire-server:` line on standard error (`specs/001-server-ca/contracts/server.md` Commands). Dispatch `run`, `healthcheck`, `bundle`, `--help`, and `--version` to stubs the story phases replace. Import the other `src/*.zig` files so their tests run under `zig build test`. Do not create a directory
- [ ] T008 Implement `parseTrustDomain` in `src/id.zig` so T004 passes, for `data-model.md` `Trust domain.Host` and `data-model.md` `Trust domain.SPIFFE ID of the authority`. Do not lowercase a host to make it pass (`specs/001-server-ca/spec.md` FR-108) (depends on T004)
- [ ] T009 Implement `load` and `loadText` in `src/config.zig` so T005 passes. Read only the file named by the caller. Accept the `server { }` block and `#` comments from `specs/001-server-ca/research.md` Decision: Reject unknown HCL keys. Apply `specs/001-server-ca/contracts/server.md` Config, and reject a host that `parseTrustDomain` in `src/id.zig` rejects. Create no directory (depends on T005, T008)

**Checkpoint**: `parseTrustDomain` and `loadText` pass their tests. The executable exists and does not create a data directory.

---

## Phase 3: User Story 1 - Open a trust domain (Priority: P1) 🎯 MVP

**Goal**: `zpire-server run -config` creates a private data directory, a self-signed ECDSA P-256 authority, and one JWT signing key, listens on the operator and node sockets, and answers `healthcheck`.

**Independent Test**: Start the server with a temporary config for `example.org` and run `healthcheck` against its operator socket (`specs/001-server-ca/spec.md` User Story 1, `specs/001-server-ca/quickstart.md` items 1 and 4).

### Tests for User Story 1

- [ ] T010 [P] [US1] Add failing `test` blocks in `src/store.zig` for a first open, a second open while the lock is held, and a load of the same material after the lock is released (`specs/001-server-ca/quickstart.md` item 4). Use a temporary directory per test
- [ ] T011 [P] [US1] Add a failing `test` block in `src/x509.zig` that issues an authority for `example.org` and checks `std.crypto.Certificate.parse` and `std.crypto.Certificate.verify` accept it as its own issuer (`specs/001-server-ca/research.md` Decision: Issue the authority with a local DER writer, `specs/001-server-ca/contracts/server.md` Authority certificate)
- [ ] T012 [P] [US1] Add failing `test` blocks in `src/operator.zig` for the frame codec, the `healthcheck` request and response, the peer check, and the socket directory and socket modes (`specs/001-server-ca/contracts/server.md` Operator frames and Config, `specs/001-server-ca/quickstart.md` item 6). Use a temporary socket path, not `/tmp/spire-server`
- [ ] T013 [P] [US1] Add failing `test` blocks in `src/server_main.zig` that spawn the `zpire_server` executable. Cover `specs/001-server-ca/spec.md` User Story 1 acceptance scenarios 1–3 and the `healthcheck` miss in Edge Cases: stdout `Server is healthy.` and exit 0 within 5 seconds; a missing data directory created so other users cannot read or write it; a second `run` on that directory exits 1 and leaves the first server unchanged; a `healthcheck` with no server exits 1 and does not print `Server is healthy.` Follow `specs/001-server-ca/quickstart.md`: one temporary `data_dir` and socket paths per test, never `/tmp/spire-server`

### Implementation for User Story 1

- [ ] T014 [P] [US1] Implement open, lock, and atomic replace in `src/store.zig` so T010 passes. Store `data-model.md` `Server state file.Fields` and enforce `data-model.md` `Server state file.Validation`. Persist `data-model.md` `X.509 authority.Private key` and `data-model.md` `JWT signing key.Private key`. Follow `data-model.md` State transitions and `specs/001-server-ca/plan.md` Storage: write a temporary sibling, fsync it, and rename it over the previous state (depends on T010)
- [ ] T015 [P] [US1] Implement authority issuance in `src/x509.zig` so T011 passes, using `src/asn1.zig` and `parseTrustDomain` from `src/id.zig`. Produce `data-model.md` `X.509 authority.Certificate`, `data-model.md` `X.509 authority.Not-before / not-after`, and `data-model.md` `X.509 authority.Identity`. Follow `specs/001-server-ca/contracts/server.md` Authority certificate (depends on T006, T008, T011)
- [ ] T016 [P] [US1] Implement bind, frames, and `healthcheck` in `src/operator.zig` so T012 passes. Enforce `data-model.md` `Operator socket peer`. Listen on the Unix paths from the loaded config, create the socket directory and sockets with the modes in `specs/001-server-ca/contracts/server.md` Config, and accept a node-socket connection only to close it (`specs/001-server-ca/plan.md` Constraints). Speak the frames in `specs/001-server-ca/contracts/server.md` Operator frames. Do not open a TCP port (depends on T012)
- [ ] T017 [US1] Implement `run -config` in `src/server_main.zig` so T013 passes. Call `load` from `src/config.zig` before creating `data_dir`, the socket directory, or either socket. On success, open `src/store.zig`, issue with `src/x509.zig` on the absent-to-created transition, and serve with `src/operator.zig` until SIGINT or SIGTERM, then release the lock and remove the sockets. On failure, use the exit helper from T007 (depends on T007, T009, T013, T014, T015, T016)

**Checkpoint**: User Story 1 is functional. `healthcheck` prints `Server is healthy.` A second `run` on the same data directory exits 1.

---

## Phase 4: User Story 2 - Read the bundle (Priority: P1)

**Goal**: `bundle show` prints the authority PEM. `bundle show -format spiffe` prints the SPIFFE bundle at sequence 1. A restart returns the same bytes.

**Independent Test**: Run `bundle show` and `bundle show -format spiffe`, restart the server on the same data directory, and compare the documents (`specs/001-server-ca/spec.md` User Story 2, `specs/001-server-ca/quickstart.md` items 2 and 3).

### Tests for User Story 2

- [ ] T018 [P] [US2] Add failing `test` blocks in `src/bundle.zig` for one PEM certificate and for the SPIFFE bundle document in `specs/001-server-ca/contracts/server.md` SPIFFE bundle document, including sequence 1, one `x509-svid` key, and one `jwt-svid` key
- [ ] T019 [P] [US2] Add failing `test` blocks in `src/server_main.zig` that spawn `zpire_server` for `specs/001-server-ca/spec.md` User Story 2 acceptance scenarios 1–3 and `specs/001-server-ca/quickstart.md` items 2 and 3. Stdout of `bundle show` is the PEM. Stdout of `bundle show -format spiffe` is the bundle document. After a restart the bytes and the sequence are unchanged. Any other `-format` exits 1. Use a fresh temporary directory and socket paths per test

### Implementation for User Story 2

- [ ] T020 [US2] Implement PEM and SPIFFE bundle encoding in `src/bundle.zig` so T018 passes. Follow `data-model.md` `Bundle.Sequence`, `data-model.md` `Bundle.Keys`, and `data-model.md` `Bundle.Refresh hint`. Encode `data-model.md` `JWT signing key.Public JWK` and `data-model.md` `JWT signing key.Life`. Use the thumbprint from `specs/001-server-ca/research.md` Decision: One JWT key is generated now and not used to sign, and the field layout in `specs/001-server-ca/contracts/server.md` SPIFFE bundle document. Do not sign a JWT-SVID (depends on T014, T015, T018)
- [ ] T021 [US2] Handle `{"cmd":"bundle","format":"pem"}` and `{"cmd":"bundle","format":"spiffe"}` in `src/operator.zig`, returning the objects in `specs/001-server-ca/contracts/server.md` Operator frames (depends on T016, T020)
- [ ] T022 [US2] Implement `bundle show [-socketPath PATH] [-format pem|spiffe]` in `src/server_main.zig` so T019 passes. Default `-format` is `pem`. Stdout is only the document. A refused peer or any other format uses the exit helper and prints no document (`specs/001-server-ca/contracts/server.md` Commands and Operator frames) (depends on T017, T019, T021)

**Checkpoint**: User Stories 1 and 2 both work. A restart prints the same bundle bytes at sequence 1.

---

## Phase 5: User Story 3 - Refuse a config this wave does not accept (Priority: P1)

**Goal**: An unknown key, a `plugins` block, a bad trust domain, a bad `ca_key_type`, or a missing `-config` exits 1 before the server listens and before a data directory is created.

**Independent Test**: Point `run -config` at a file that contains `plugins` and confirm the process exits 1 without creating the data directory (`specs/001-server-ca/spec.md` User Story 3, `specs/001-server-ca/quickstart.md` item 5).

### Tests for User Story 3

- [ ] T023 [P] [US3] Add failing `test` blocks in `src/server_main.zig` that spawn `zpire_server` for `specs/001-server-ca/spec.md` User Story 3 acceptance scenarios 1–4 and `specs/001-server-ca/quickstart.md` item 5. Each case exits 1, prints one `zpire-server:` line on standard error, and leaves no `data_dir`. Cover no `-config`, a trust domain with a port, an empty host, uppercase letters, a character outside the host set, `bind_address`, `bind_port`, `plugins`, another unknown key, and `ca_key_type = "rsa-2048"`. Use a temporary path that does not exist before the test

### Implementation for User Story 3

- [ ] T024 [US3] Make `run` in `src/server_main.zig` pass T023. A missing `-config`, an unknown flag, or any error from `load` in `src/config.zig` exits 1 through the T007 helper before `data_dir`, the socket directory, or either socket is created (`specs/001-server-ca/spec.md` FR-107, `specs/001-server-ca/contracts/server.md` Config). Extend `src/config.zig` if a case in T005 or T023 still loads (depends on T009, T017, T023)

**Checkpoint**: A config this wave does not accept exits 1 and leaves no data directory. A valid config from User Story 1 still starts.

---

## Phase 6: User Story 4 - Ask who this is (Priority: P2)

**Goal**: `--help` and `--version` exit 0 and create no data directory. `token`, `entry`, `agent`, `federation`, an unknown command, and an unknown flag exit 1.

**Independent Test**: Run `--help` and `--version` (`specs/001-server-ca/spec.md` User Story 4, `specs/001-server-ca/quickstart.md` items 7 and 8).

### Tests for User Story 4

- [ ] T025 [P] [US4] Add failing `test` blocks in `src/server_main.zig` that spawn `zpire_server` for `specs/001-server-ca/spec.md` User Story 4 acceptance scenarios 1–2, FR-110, and `specs/001-server-ca/quickstart.md` items 7 and 8. `--help` exits 0, names `zpire-server`, and lists the commands in `specs/001-server-ca/contracts/server.md` Commands. `--version` exits 0 and prints `zpire-server 0.0.0`. `token`, `entry`, `agent`, `federation`, an unknown command, and an unknown flag exit 1. Run each test with a temporary working directory and assert no directory was created

### Implementation for User Story 4

- [ ] T026 [US4] Implement `--help` and `--version` in `src/server_main.zig` so the matching assertions in T025 pass (`specs/001-server-ca/contracts/server.md` Commands, `specs/001-server-ca/spec.md` FR-109) (depends on T007, T025)
- [ ] T027 [US4] Reject `token`, `entry`, `agent`, `federation`, any other unknown command, and any unknown flag in `src/server_main.zig` so the remaining assertions in T025 pass. Exit 1 through the T007 helper and create no directory (`specs/001-server-ca/spec.md` FR-107 and FR-110) (depends on T026)

**Checkpoint**: `--help` and `--version` exit 0. An unimplemented command exits 1. No data directory is created.

---

## Phase 7: Polish & Cross-Cutting Concerns

**Purpose**: Constitution check and the quickstart gate for the whole wave

- [ ] T028 [P] Check `src/server_main.zig`, `src/config.zig`, `src/id.zig`, `src/asn1.zig`, `src/x509.zig`, `src/bundle.zig`, `src/store.zig`, and `src/operator.zig` against `.specify/memory/constitution.md` Principles I–V and Product. Fix any file that links OpenSSL or another C library, opens a TCP port, reads an environment variable, writes a private key outside `data_dir`, or logs a private key
- [ ] T029 Run `zig build test` and confirm every outcome in `specs/001-server-ca/quickstart.md` What the tests show. A failed test must remove its temporary directory, and nothing stays listening

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: No dependencies. Start immediately
- **Foundational (Phase 2)**: Depends on Setup. Blocks every user story
- **User Story 1 (Phase 3)**: Depends on Foundational. No dependency on US2, US3, or US4
- **User Story 2 (Phase 4)**: Depends on User Story 1. It reads the authority and the JWT key that `run` stored
- **User Story 3 (Phase 5)**: Depends on Foundational for `load`, and on User Story 1 for the `run` function it guards. Independently testable with a rejected config and no healthy server
- **User Story 4 (Phase 6)**: Depends on the exit helper in Foundational. Serialized behind the other stories because it edits `src/server_main.zig`
- **Polish (Phase 7)**: Depends on US1–US4

### User Story Dependencies

- **User Story 1 (P1)**: After Foundational. Creates the trust domain, the keys, the sockets, and `healthcheck`
- **User Story 2 (P1)**: After US1. Same stored keys, new document and CLI
- **User Story 3 (P1)**: After US1's `run` exists. Does not need a successful bundle
- **User Story 4 (P2)**: After the exit helper. No data directory and no sockets

### Within Each User Story

- Failing tests before implementation
- `src/store.zig` and `src/x509.zig` before `run` serves
- `src/bundle.zig` before the bundle frame and the `bundle show` CLI
- `config.load` before any `mkdir` of `data_dir`

### Parallel Opportunities

- T001, T002, and T003 touch different files
- T004, T005, T006, and T007 touch different files
- T010, T011, T012, and T013 touch different files; T014, T015, and T016 can then run together
- T018 and T019 can run together
- T008, T009, T017, T020, T021, T022, T024, T026, and T027 are sequential: each depends on an earlier task or shares a file with one
- US2, US3, and US4 all edit `src/server_main.zig` or `src/operator.zig` after US1, so the story phases stay in order

---

## Parallel Example: User Story 1

```bash
# Failing tests together:
Task: "T010 store tests in src/store.zig"
Task: "T011 authority parse/verify test in src/x509.zig"
Task: "T012 frame, peer, and mode tests in src/operator.zig"
Task: "T013 healthcheck process tests in src/server_main.zig"

# Implementation together after those tests:
Task: "T014 store in src/store.zig"
Task: "T015 authority issuance in src/x509.zig"
Task: "T016 operator socket in src/operator.zig"
```

## Parallel Example: User Story 2

```bash
Task: "T018 bundle document tests in src/bundle.zig"
Task: "T019 bundle show process tests in src/server_main.zig"
```

## Parallel Example: User Story 3

```bash
Task: "T023 rejected-config process tests in src/server_main.zig"
```

## Parallel Example: User Story 4

```bash
Task: "T025 help, version, and unknown-command tests in src/server_main.zig"
```

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Complete Phase 1: Setup
2. Complete Phase 2: Foundational
3. Complete Phase 3: User Story 1
4. **STOP and VALIDATE**: `healthcheck` prints `Server is healthy.` and a second `run` exits 1
5. The wave is not done until US2, US3, US4, and the quickstart gate pass

### Incremental Delivery

1. Setup + Foundational → executable, strict `loadText`, no listener
2. User Story 1 → private trust domain and `healthcheck` (MVP)
3. User Story 2 → PEM and SPIFFE bundle, stable across restart
4. User Story 3 → rejected configs leave no directory
5. User Story 4 → `--help`, `--version`, and rejected commands
6. Polish → `zig build test` matches `quickstart.md`

### Parallel Team Strategy

After Foundational:

1. One implementer writes `src/store.zig` and `src/x509.zig`
2. Another writes `src/operator.zig` and `src/bundle.zig`
3. `src/server_main.zig` stays with one implementer, in story order US1 → US2 → US3 → US4

---

## Notes

- [P] tasks use different files and do not wait on an incomplete task
- [USn] maps to the user story in `spec.md`
- Field rules are cited as `data-model.md` `Entity.field`. The canonical text stays in `data-model.md`
- The only task-specific narrowing is FR-108 on T008: do not lowercase a host to accept it
- Commit after each task or logical group
- Stop at any checkpoint and run that story's tests
- Do not add `token`, `entry`, `agent`, or `federation` behavior in this wave. Those commands exit 1
