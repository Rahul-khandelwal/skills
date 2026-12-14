# Java 17 Delta Reference (JDK 12–17)

Cumulative delta on top of Java 11. Apply these finalized JDK 12–17 language features and `java.*` standard-library APIs when `tier` is `17` or higher.

## Language & Diagnostics

- **Switch expressions** (JDK 14, JEP 361):
  - Prefer arrow labels (`case A, B -> expr;`) and `yield` in multi-statement blocks to eliminate fall-through bugs.
- **Text blocks** (JDK 15, JEP 378):
  - Use `""" ... """` for multi-line SQL, JSON, HTML, or test payloads instead of escaped string concatenations.
- **Pattern matching for `instanceof`** (JDK 16, JEP 394):
  - Replace `if (obj instanceof String) { String s = (String) obj; ... }` with `if (obj instanceof String s) { ... }`.
- **Records** (JDK 16, JEP 395):
  - Use `record Point(int x, int y) {}` (including local records inside methods) for transparent, immutable data carriers instead of boilerplate POJOs.
- **Sealed classes and interfaces** (JDK 17, JEP 409):
  - Model closed algebraic type hierarchies with `sealed interface Result permits Success, Failure` (`final`, `sealed`, or `non-sealed` subtypes).
- **Runtime & diagnostics**:
  - Helpful `NullPointerException` messages pinpointing the null dereference (JDK 14, JEP 358); strongly encapsulated JDK internals (JDK 17, JEP 403); strict floating-point semantics restored (JDK 17, JEP 306).

## Standard Library Replacements

| Legacy Pattern (Java <= 11) | Idiomatic Java 17 Replacement |
| :--- | :--- |
| `stream.collect(Collectors.toUnmodifiableList())` | `stream.toList()` (JDK 16) |
| `stream.flatMap(x -> ok ? Stream.of(y) : Stream.empty())` | `stream.mapMulti((x, consumer) -> { if (ok) consumer.accept(y); })` (JDK 16) |
| Two separate stream passes or custom accumulator for two aggregations | `Collectors.teeing(c1, c2, merger)` (JDK 12) |
| Manual byte-buffer comparison of two files | `Files.mismatch(path1, path2)` (JDK 12) |
| `String.format(template, args...)` | `template.formatted(args...)` (JDK 15) |
| Manual line indentation / transform helpers | `str.indent(n)`, `str.transform(fn)`, `str.stripIndent()` (JDK 12 / 15) |
| Manual hex string formatting/parsing loops | `java.util.HexFormat` (`HexFormat.of().formatHex(bytes)`) (JDK 17) |
| `Clock` when only timestamps are needed | `java.time.InstantSource` (JDK 17) |
| Legacy `java.util.Random` usage | `java.util.random.RandomGenerator` / `RandomGeneratorFactory` (JDK 17, JEP 356) |
| Custom deserialization allow/deny wiring | Context-specific deserialization filters (`ObjectInputFilter.Config`) (JDK 17, JEP 415) |
| JNI workarounds for Unix-domain IPC | Unix-domain socket channels (`UnixDomainSocketAddress`) (JDK 16, JEP 380) |

## Notes & Caveats

- **Preview gate**: Pattern Matching for `switch` was only a Preview feature in JDK 17 (JEP 406); do **not** emit `switch` type patterns unless `tier >= 21` or `preview=true`.
- `Stream.toList()` returns an unmodifiable `List` that permits `null` elements (unlike `List.copyOf`).
- Preserve JPA entities, Jackson DTOs, or mutable framework contracts rather than blindly converting them into `record`s.
