# TLA+ template for sync / concurrency

Use this only when the skill's model-checking decision rules pass. This is a blueprint, not the production code. Keep actions and state names aligned with the real protocol, and re-check after protocol changes.

Source pattern: Ben Holmes, [It's time to fix your agent's verification loop](https://x.com/BHolmesDev/status/2138010573598032078). Tools: [TLA+](https://lamport.azurewebsites.net/tla/tla.html), [Learn TLA+](https://learntla.com/). Small-scope note: [small-scope hypothesis](https://protocols-made-fun.com/small-scope.html).

## Invariant to protect

Syncing a note must never silently overwrite an unseen edit from another device. Keep both versions (a conflict file).

## Spec sketch

Save as `Sync.tla` and model-check with TLC. Start with `Clients = {c1, c2}` or three clients. Increase only if a bug still hides.

```tla
------------------------------ MODULE Sync ------------------------------
EXTENDS Naturals, Sequences, FiniteSets, TLC

CONSTANTS Clients, MaxVersion

VARIABLES server, local, conflicts

vars == <<server, local, conflicts>>

Init ==
  /\ server = [content |-> "", version |-> 0]
  /\ local = [c \in Clients |-> [content |-> "", version |-> 0, dirty |-> FALSE]]
  /\ conflicts = {}

Edit(c) ==
  /\ local' = [local EXCEPT ![c].content = "edit", ![c].dirty = TRUE]
  /\ UNCHANGED <<server, conflicts>>

SyncRead(c) ==
  /\ local[c].dirty = FALSE
  /\ local' = [local EXCEPT ![c].content = server.content,
                             ![c].version = server.version]
  /\ UNCHANGED <<server, conflicts>>

SyncWrite(c) ==
  /\ local[c].dirty = TRUE
  /\ IF local[c].version = server.version
       THEN /\ server' = [content |-> local[c].content,
                          version |-> server.version + 1]
            /\ local' = [local EXCEPT ![c].version = server.version + 1,
                                      ![c].dirty = FALSE]
            /\ UNCHANGED conflicts
       ELSE /\ conflicts' = conflicts \cup {local[c].content}
            /\ local' = [local EXCEPT ![c].dirty = FALSE]
            /\ UNCHANGED server
  /\ server.version < MaxVersion

Next ==
  \/ \E c \in Clients: Edit(c)
  \/ \E c \in Clients: SyncRead(c)
  \/ \E c \in Clients: SyncWrite(c)

Spec == Init /\ [][Next]_vars

\* No silent overwrite: a dirty client write against a newer server
\* version must record a conflict instead of replacing unseen content.
NoSilentOverwrite ==
  \A c \in Clients:
    local[c].dirty /\ local[c].version < server.version =>
      server.content /= local[c].content \/ conflicts /= {}

=============================================================================
```

## TLC config sketch

```text
CONSTANTS
  Clients = {c1, c2}
  MaxVersion = 3
INIT Init
NEXT Next
INVARIANT NoSilentOverwrite
```

If TLC finds a counterexample, reproduce that action sequence in the real sync code before changing the invariant to match a bug.
