# Java 11 Baseline Reference (JDK 9–11)

Use these finalized JDK 9–11 language features and `java.*` standard-library APIs whenever the target module configures Java 11.

## Language & Runtime

- **Local-variable type inference (`var`)** (JDK 10, JEP 286; lambda parameters in JDK 11, JEP 323):
  - Prefer `var` when the initializer makes the type obvious (e.g., `var entries = new ArrayList<String>();`, `var client = HttpClient.newHttpClient();`). Keep explicit types when the right-hand side is ambiguous or hides an important interface/numeric distinction.
  - Use `var` in lambda parameters when annotations or modifiers are needed: `(@NonNull var item) -> ...`.
- **Try-with-resources with effectively final variables** (JDK 9):
  - Reuse existing effectively final `AutoCloseable` variables directly in `try (resource)` instead of declaring redundant local aliases.
- **Private methods in interfaces** (JDK 9):
  - Extract shared helper logic between `default` interface methods into `private` (or `private static`) interface methods.
- **Java Platform Module System** (JDK 9, JEP 261):
  - Respect `module-info.java` exports/requires boundaries if present.
- **Single-file source execution** (JDK 11, JEP 330):
  - Standalone `.java` utilities can be executed directly with `java MyScript.java` without a prior `javac` step.

## Standard Library Replacements

| Legacy Pattern (Java <= 8) | Idiomatic Java 11 Replacement |
| :--- | :--- |
| `Collections.unmodifiableList(Arrays.asList("a", "b"))` | `List.of("a", "b")` (`Set.of`, `Map.of`, `Map.ofEntries` + `Map.entry`) |
| `Collections.unmodifiableList(new ArrayList<>(src))` | `List.copyOf(src)` (`Set.copyOf`, `Map.copyOf`) |
| `HttpURLConnection` / third-party client for basic HTTP | `java.net.http.HttpClient` (`HttpRequest`, `HttpResponse.BodyHandlers`) |
| `str.trim().isEmpty()` | `str.isBlank()` (Unicode-aware) |
| `str.trim()` (when Unicode whitespace matters) | `str.strip()`, `str.stripLeading()`, `str.stripTrailing()` |
| `Arrays.stream(str.split("\\R"))` | `str.lines()` |
| `String.join("", Collections.nCopies(n, s))` | `s.repeat(n)` |
| `Paths.get(...)` + `new String(Files.readAllBytes(p), UTF_8)` | `Path.of(...)` + `Files.readString(path)` / `Files.writeString(path, text)` |
| `!opt.isPresent()` | `opt.isEmpty()` |
| `opt.get()` | `opt.orElseThrow()` (no-arg) |
| `if (opt.isPresent()) { ... } else { ... }` | `opt.ifPresentOrElse(val -> ..., () -> ...)` |
| `opt.isPresent() ? opt : fallbackOpt` | `opt.or(() -> fallbackOpt)` |
| `opt.map(Stream::of).orElseGet(Stream::empty)` | `opt.stream()` |
| `x -> !predicate.test(x)` | `Predicate.not(predicate)` |
| `list.toArray(new String[0])` | `list.toArray(String[]::new)` |
| `Stream.ofNullable` / loop-with-break filtering | `Stream.ofNullable(x)`, `takeWhile`, `dropWhile`, 3-arg `Stream.iterate(seed, hasNext, next)` |
| `Thread.currentThread().getStackTrace()` inspection | `StackWalker.getInstance()` |
| Parsing OS PIDs via JMX `RuntimeMXBean` | `ProcessHandle.current().pid()` |

## Notes & Caveats

- `List.of`, `Set.of`, `Map.of`, and `*copyOf` reject `null` elements/keys/values (throwing `NullPointerException`) and return unmodifiable collections.
- `HttpClient` supports HTTP/2 and WebSockets out of the box; prefer sharing a single `HttpClient` instance rather than creating one per request.
- Java EE and CORBA modules (`javax.xml.bind`, `javax.activation`, etc.) were removed in JDK 11 (JEP 320); rely on explicit build dependencies if an app uses them.
