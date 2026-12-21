# Challenge Specifications

Status: v1.2 — incorporates the Phase 0 architecture review corrections
(2026-12-20) and the Phase 0 audit remediation (2026-12-21, CASCADE's canary
disclosure model corrected — see §1 and `PHASE_0_AUDIT_REMEDIATION.md`). No
source code, binaries, or exploits exist yet; this is the design layer only.

## Roster

| # | Name | Category | Primary Vuln Class | Core Technique |
|---|---|---|---|---|
| 1 | CASCADE | Stack Exploitation | Stack buffer overflow | Canary + libc leak → `ret2libc` |
| 2 | GADGETSMITH | ROP | Stack overflow, full mitigations | PIE+libc leak → ROP chain (`ret2csu` assumption **unverified**, §2) |
| 3 | ECHO CHAMBER | Format String | Uncontrolled format string | Read+write primitives → GOT overwrite |
| 4 | PHANTOM ALLOCATOR | Heap Exploitation | UAF / double-free | Tcache poisoning → function-pointer-table overwrite (**corrected**, §4) |
| 5 | GHOST LINKER | Advanced ELF / RE | Hidden logic + secondary write bug | Static RE → GOT overwrite to hidden path |

## Mitigation Matrix

| Challenge | Canary | NX | PIE | RELRO | Stripped |
|---|---|---|---|---|---|
| CASCADE | On (leak req'd) | On | Off | Partial | No |
| GADGETSMITH | On (leak req'd) | On | On | Full | No |
| ECHO CHAMBER | Off | On | On | Partial (deliberate — GOT must stay writable) | No |
| PHANTOM ALLOCATOR | On | On | On | **Full** (now internally consistent, §4) | Partial |
| GHOST LINKER | On | On | On | Partial | Yes (core logic) |

NX stays on everywhere.

## §1 CASCADE — Stack Exploitation

**Vulnerability:** an unbounded stack write in the main input routine gives
return-address control.

**Canary disclosure mechanism — corrected (Phase 0 audit, 2026-12-21).** The
previous wording only accounted for disclosing the canary's low-order byte,
which is not enough: the full 8-byte canary is what's checked against the
stack on return, so all 8 bytes — including the 7 genuinely randomized ones,
not just the known-zero low byte — must become observable. Exact model:

The program offers a "session banner" feature that runs *before* the
vulnerable read. It reads the player's handle into a local `char` buffer.
With stack-protector active, GCC's variable reordering places `char`-array
locals immediately below the canary on the stack by default — that
placement is *why* the canary can catch an overflow into it, and it's also
what makes this buffer adjacent to the canary without any special layout
trick. The banner echo then writes back `sizeof(handle_buf) + 8` raw bytes
via a length-based `write()`/`fwrite()` call — never a NUL-terminated string
function — where the extra 8 bytes are exactly the canary's full width.
Because this is a raw byte dump (length-based, not string-based), **all 8
canary bytes come back verbatim in one shot**, including the low-order null
byte that a `printf("%s", ...)`-style leak would have stopped at. The player
slices the last 8 bytes off the echoed buffer to recover the complete,
correct canary value — not just its known byte — for the overflow that
follows in the same connection. The canary is per-process (randomized at
program start) but constant for the life of that connection, so one
echo-leak is valid for the rest of the session.

**Path:** echo-leak the canary → leak a libc pointer (a printed GOT entry
works, since PIE is off and RELRO is only Partial here) to defeat ASLR →
stack-aligned `ret2libc` call to `system("/bin/sh")`.

**Learning objectives:** SysV x86-64 calling convention, stack frame layout,
why glibc canaries end in a null byte and what that implies for leak
technique, stack alignment before a libc call, ASLR defeat via leak.

**Why advanced:** three coordinated primitives (canary leak, libc-base leak,
aligned call) — not a single-stage `ret2win`.

## §2 GADGETSMITH — ROP

**Vulnerability:** the same overflow primitive class as CASCADE, but canary,
NX, full PIE, and Full RELRO are all active.

**`ret2csu` — unverified, per Phase 0 review.** This design assumes the
classic `__libc_csu_init` gadget sequence (`pop rbx; pop rbp; pop r12; pop
r13; pop r14; pop r15; ret` plus the adjacent mov/call block) survives in the
actual compiled binary. That isn't guaranteed — it depends on GCC version
and optimization level, and can be shaped differently or optimized away.

- **Verification step (added to Phase 2):** immediately after the first
  `make release`, run `ROPgadget --binary <release-binary> | grep -iE "pop
  r(1[2-5]|bx|bp)"` *before* writing a line of the exploit.
- **Fallback if absent:** either use whatever 3-register-control gadgets the
  compiler did emit (checked the same way), or restructure the win condition
  to need only two controlled arguments so `ret2csu` isn't load-bearing.

The design is not locked until this check runs against the real binary.

**Path:** leak canary + PIE base → build a ROP chain entirely from leaked
binary/libc gadgets, using `ret2csu` (or its fallback) to control a register
with no direct gadget.

**Learning objectives:** gadget discovery (ROPgadget/pwntools), `ret2csu`
mechanics or its fallback, operating under Full RELRO (GOT is read-only, so
the chain reaches `execve`/`system` directly, never via GOT).

**Why advanced:** all four standard mitigations simultaneously, plus a
3-argument call.

## §3 ECHO CHAMBER — Format String

**Vulnerability:** an unguarded `printf(user_input)` gives both an
arbitrary-read primitive (`%p`/`%s`/direct parameter access) and an
arbitrary-write primitive (`%n`/`%hn`). RELRO is deliberately Partial — the
GOT overwrite is the intended win path, specifically to demonstrate why Full
RELRO matters (contrast with PHANTOM ALLOCATOR below, which teaches the same
lesson from the opposite direction).

**Path:** the read leak reveals stack values/PIE/libc pointers → the write
primitive overwrites a GOT entry (e.g. a frequently-called libc function) to
redirect execution.

**Learning objectives:** direct parameter access (`%6$p`), byte-wise `%hn`
writes, GOT-overwrite methodology, RELRO's actual scope.

**Why advanced:** combining the read leak and the write primitive into one
coherent exploit, not two separate toy demos.

## §4 PHANTOM ALLOCATOR — Heap Exploitation (corrected)

**Original design flaw (caught in Phase 0 review):** v1.0 specified Full
RELRO *and* a GOT-overwrite win path via tcache poisoning. Full RELRO maps
the entire GOT read-only after relocation — any write primitive targeting it
simply segfaults. That combination cannot work as written.

**Fix:** keep Full RELRO (preserves the mitigation profile and difficulty);
retarget the write primitive at the program's own menu dispatch table — a
static array of function pointers (`alloc`/`edit`/`view`/`free`) stored in
`.data`, which RELRO does **not** protect (RELRO's scope is `.got`/`.got.plt`
only, not arbitrary program-defined writable globals). This is arguably a
better lesson than the original: it teaches that RELRO protects the
dynamic-linking GOT specifically, not "every function pointer in the
program" — a common misconception worth correcting at the advanced tier.

**Vulnerability:** a genuine use-after-free in the menu-driven allocator —
not a naive double-free, since the target glibc's tcache "key" double-free
guard would simply abort that path.

**Path:** the UAF gives a second live reference to a freed chunk → a
separate leak primitive provides a heap address so the safe-linking-mangled
`fd` pointer can be forged → the forged pointer lands a tcache-poisoning
write on the `.data` dispatch table → overwriting one entry (e.g.
redirecting the `free` command's pointer to `system`, with the call site
already passing the current chunk's own content as the argument, so a chunk
containing `"/bin/sh"` plus the hijacked `free` entry is a complete win
condition) redirects execution.

**Learning objectives:** chunk/tcache metadata layout, why modern glibc's
double-free guard and safe-linking exist and how a genuine UAF sidesteps
them, the real scope of RELRO protection, converting an arbitrary-allocation
primitive into control-flow hijack via an application-defined target instead
of the GOT.

**Why advanced:** requires reasoning about which glibc hardening applies and
why the given bug still works around it — deliberately not a 2017-era
"intro tcache dup," and now technically self-consistent with its own
mitigation profile.

## §5 GHOST LINKER — Advanced ELF / Reverse Engineering

**Vulnerability:** a partially stripped binary hides a flag-printing routine
never reached by the visible menu, plus a small, intentionally easy
secondary write bug elsewhere (RELRO here is Partial, so this one can
legitimately target the GOT).

**Path:** find the hidden routine and the secondary bug via Ghidra/objdump
(the hard part) → overwrite a GOT entry to redirect a call into the hidden
routine (the easy part, by design).

**Learning objectives:** ELF internals (`.dynsym`/`.dynstr`/`.rela.plt`),
lazy binding/PLT-GOT resolution, combining static and dynamic analysis with
a memory-corruption primitive.

**Why advanced:** the exploit primitive is deliberately simple; the
challenge is spending real effort in Ghidra to even know what to target —
mirroring real-world "find it before you can exploit it" work.
