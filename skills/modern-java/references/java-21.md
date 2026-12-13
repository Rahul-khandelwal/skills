# Java 21 Delta Reference (JDK 18–21)

Cumulative delta on top of Java 17. Apply these finalized JDK 18–21 language features, concurrency primitives, and `java.*` standard-library APIs when `tier` is `21` or higher.

## Language

- **Record patterns** (JDK 21, JEP 440):
  - Deconstruct records directly in `instanceof` and `switch`: `case Point(var x, var y) -> ...` (including nested record patterns).
- **Pattern matching for `switch`** (JDK 21, JEP 441):
  - Match on type patterns with optional `when` guards and explicit `case null`:
    ```java
    return switch (obj) {
        case null -> "none";
        case String s when !s.isEmpty() -> s;
        case Integer i -> Integer.toString(i);
        default -> obj.toString();
    };
    ```

## Concurrency & Runtime

- **Virtual threads** (JDK 21, JEP 444):
  - Use `Thread.ofVirtual().start(task)` or `Executors.newVirtualThreadPerTaskExecutor()` for high-throughput blocking I/O workloads instead of sizing large platform thread pools.
- **`ExecutorService` lifecycle** (JDK 19):
  - `ExecutorService` extends `AutoCloseable`; manage short-lived executors with `try (var executor = Executors.newVirtualThreadPerTaskExecutor()) { ... }`.
- **Runtime defaults**:
  - UTF-8 is the default charset across all operating systems and locales (JDK 18, JEP 400).
  - Simple Web Server (`jwebserver` / `com.sun.net.httpserver.SimpleFileServer`, JDK 18, JEP 408) and Generational ZGC (`-XX:+UseZGC -XX:+ZGenerational`, JDK 21, JEP 439).

## Standard Library Replacements

| Legacy Pattern (Java <= 17) | Idiomatic Java 21 Replacement |
| :--- | :--- |
| `list.get(0)` / `list.get(list.size() - 1)` | `list.getFirst()` / `list.getLast()` (`SequencedCollection`, JDK 21, JEP 431) |
| Manual reverse iteration or `Collections.reverse` copy | `collection.reversed()` (`SequencedCollection` / `SequencedSet` / `SequencedMap`, JEP 431) |
| `Math.max(min, Math.min(max, value))` | `Math.clamp(value, min, max)` / `StrictMath.clamp(...)` (JDK 21) |
| Custom regex splitting preserving delimiters | `str.splitWithDelimiters(regex, limit)` (JDK 21) |
| Loop appending repeated chunks to `StringBuilder` | `sb.repeat(cs, count)` / `sb.repeat(codePoint, count)` (JDK 21) |
| Custom Unicode code-point emoji tables | `Character.isEmoji(codePoint)` and related emoji predicates (JDK 21) |
| Manual `HttpClient` executor shutdown without `AutoCloseable` | `try (var client = HttpClient.newHttpClient()) { ... }` (`close()`, `shutdown()`, `awaitTermination()`, JDK 21) |
| Custom hybrid key-encapsulation wrappers | `javax.crypto.KEM` (JDK 21, JEP 452) |

## Notes & Caveats

- **Virtual thread pinning in JDK 21**: Blocking I/O inside a `synchronized` block or method pins the virtual thread to its carrier OS thread in JDK 21. Prefer `java.util.concurrent.locks.ReentrantLock` around blocking I/O until JDK 24+ (JEP 491).
- Do not pool virtual threads; create a new virtual thread per task.
