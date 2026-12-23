# Java 25 Delta Reference (JDK 22–25)

Cumulative delta on top of Java 21. Strictly separate finalized JDK 22–25 APIs (safe by default) from `--enable-preview` / incubator APIs (only when explicitly enabled).

## A. Finalized Features (Safe by Default — No Preview Flags Needed)

### Language & Source Ergonomics

- **Unnamed variables and patterns (`_`)** (JDK 22, JEP 456):
  - Use `_` for unused catch exceptions (`catch (NumberFormatException _)`), unused lambda parameters (`(_, v) -> ...`), unused loop variables, or unused record pattern components (`case Point(var x, _)`).
- **Multi-file source-code program launcher** (JDK 22, JEP 458):
  - `java Foo.java` resolves and compiles multi-file source trees directly.
- **Markdown documentation comments (`///`)** (JDK 23, JEP 467):
  - Prefer `///` Markdown doc comments for clean Javadoc prose, code blocks, and links.
- **Module import declarations** (JDK 25, JEP 511):
  - `import module java.base;` imports all packages exported by a module cleanly.
- **Compact source files, instance `main()`, & `java.lang.IO`** (JDK 25, JEP 512):
  - Scripts and small utilities can omit enclosing class boilerplate and use `void main()` with `IO.println(...)` / `IO.readln(...)`.
- **Flexible constructor bodies** (JDK 25, JEP 513):
  - Place argument validation and preparation statements before `super(...)` or `this(...)` (without referencing uninitialized `this` fields or methods).

### Standard Library & Concurrency

- **Stream Gatherers** (JDK 24, JEP 485):
  - Use `stream.gather(Gatherers.windowFixed(n))`, `windowSliding(n)`, `fold(...)`, `scan(...)`, `mapConcurrent(...)`, or custom `java.util.stream.Gatherer` implementations instead of stateful collectors or manual loops.
- **Scoped Values** (JDK 25, JEP 506):
  - Prefer `java.lang.ScopedValue` (`ScopedValue.where(KEY, val).run(...)` / `call(...)`) over `ThreadLocal` for immutable per-task/virtual-thread context propagation.
- **Synchronize virtual threads without pinning** (JDK 24, JEP 491):
  - `synchronized` no longer pins virtual threads to carrier OS threads when blocking on JDK 24+.
- **Foreign Function & Memory API** (JDK 22, JEP 454):
  - Replace `sun.misc.Unsafe` off-heap access and boilerplate JNI bindings with `java.lang.foreign.*` (`MemorySegment`, `Arena`, `Linker`).
- **Class-File API** (JDK 24, JEP 484):
  - Use `java.lang.classfile.*` (`ClassFile`) for bytecode generation and transformation without external ASM version skew.
- **Cryptography**:
  - Key Derivation Function API `javax.crypto.KDF` (JDK 25, JEP 510; the JDK ships HKDF only, so Argon2 and other algorithms need a third-party provider); Quantum-Resistant ML-KEM and ML-DSA (JDK 24, JEP 496, JEP 497).

### JVM & Runtime

- AOT class loading & linking / method profiling / CLI ergonomics (JDK 24–25, JEP 483, JEP 514, JEP 515); Compact Object Headers (JDK 25, JEP 519); Generational Shenandoah (JDK 25, JEP 521).
- Security Manager is permanently disabled (JDK 24, JEP 486); `sun.misc.Unsafe` memory-access methods are deprecated for removal and warn on use (JDK 23–24, JEP 471, JEP 498).

## B. Preview & Incubator Features (Strictly Gated)

### `--enable-preview` Required (`preview=true` only)

Never emit these unless `preview=true` is explicitly detected in the active module's build configuration. This list describes `major_version=25` only: preview APIs change between releases (for example, `StableValue` was replaced by `LazyConstant` in JDK 26), so on newer JDKs verify the API for that exact release first.

- **Stable Values** (`java.lang.StableValue`) — 1st Preview in JDK 25 (JEP 502).
- **Structured Concurrency** (`StructuredTaskScope`, `Joiner`) — 5th Preview in JDK 25 (JEP 505).
- **Primitive Types in Patterns, `instanceof`, and `switch`** — 3rd Preview in JDK 25 (JEP 507).
- **PEM Encodings of Cryptographic Objects** — 1st Preview in JDK 25 (JEP 470).

### Incubator Module Required

Never emit unless `--add-modules jdk.incubator.vector` is explicitly configured:

- **Vector API** (`jdk.incubator.vector`) — 10th Incubator in JDK 25 (JEP 508).

## C. Withdrawn / Removed (Do NOT Emit)

- **String Templates (`STR."..."`, JEP 430 / JEP 459)**: Previewed in JDK 21–22 and withdrawn before JDK 23. They do **not** compile in JDK 23–25 even with `--enable-preview`.
