import java.io.InputStream;
import java.lang.annotation.Annotation;
import java.lang.reflect.Field;
import java.lang.reflect.InvocationHandler;
import java.lang.reflect.InvocationTargetException;
import java.lang.reflect.Method;
import java.lang.reflect.Modifier;
import java.lang.reflect.Proxy;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.TreeSet;
import java.util.stream.Stream;

/**
 * Runs tests/*_spec.lua on the game's own Lua VM (Kahlua), without starting the game.
 *
 * <p>The game's classes are newer than most installed JDKs can compile against, so this file reaches them only through
 * reflection: any JDK from 17 on compiles it, and the game's own Java runs it. Use tools/test.cmd.
 */
public final class KahluaRunner {
    private static final int OP_GETGLOBAL = 5;
    private static final int OP_SETGLOBAL = 7;

    private final Path root;
    private final Object platform;
    private final Class<?> functionType;
    private final Class<?> tableType;
    private final Method rawset;
    private final Method newTable;
    private final Method compile;
    private final Method frameGet;
    private final Method framePush;

    private interface HostFunction {
        Object call(Object[] args) throws Exception;
    }

    private KahluaRunner(Path root) throws Exception {
        this.root = root;
        Class<?> platformType = Class.forName("se.krka.kahlua.j2se.J2SEPlatform");
        platform = platformType.getMethod("getInstance").invoke(null);
        newTable = platformType.getMethod("newTable");
        functionType = Class.forName("se.krka.kahlua.vm.JavaFunction");
        tableType = Class.forName("se.krka.kahlua.vm.KahluaTable");
        rawset = tableType.getMethod("rawset", Object.class, Object.class);
        compile = Class.forName("se.krka.kahlua.luaj.compiler.LuaCompiler")
            .getMethod("loadstring", String.class, String.class, tableType);
        Class<?> frameType = Class.forName("se.krka.kahlua.vm.LuaCallFrame");
        frameGet = frameType.getMethod("get", int.class);
        framePush = frameType.getMethod("push", Object.class);
    }

    public static void main(String[] args) throws Exception {
        KahluaRunner runner = new KahluaRunner(Path.of(args[0]).toAbsolutePath().normalize());
        String only = args.length > 1 ? args[1] : "";
        int files = 0;
        int failed = 0;
        for (String spec : runner.files("tests", "_spec.lua")) {
            if (spec.contains(only)) {
                files++;
                failed += runner.runSpec(spec) ? 0 : 1;
            }
        }
        if (files == 0) {
            System.out.println("No test files found");
        }
        System.out.println(failed == 0 && files > 0 ? "ALL PASSED" : "FAILED");
        System.exit(failed == 0 && files > 0 ? 0 : 1);
    }

    /** Every test file gets its own Lua state. tests/support/Main.lua runs it and returns true when all tests passed. */
    private boolean runSpec(String spec) throws Exception {
        Object env = platform.getClass().getMethod("newEnvironment").invoke(platform);
        Class<?> platformInterface = Class.forName("se.krka.kahlua.vm.Platform");
        Class<?> threadType = Class.forName("se.krka.kahlua.vm.KahluaThread");
        Object thread = threadType.getConstructor(platformInterface, tableType).newInstance(platform, env);
        threadType.getField("debugOwnerThread").set(thread, Thread.currentThread());
        set(env, "host", hostTable());
        set(env, "SPEC", spec);
        Object main = load("tests/support/Main.lua", env);
        Object[] result = (Object[]) threadType.getMethod("pcall", Object.class, Object[].class)
            .invoke(thread, main, new Object[0]);
        if (Boolean.TRUE.equals(result[0])) {
            return result.length > 1 && Boolean.TRUE.equals(result[1]);
        }
        System.out.println("FAIL " + spec);
        for (int i = 1; i < result.length; i++) {
            System.out.println("  " + result[i]);
        }
        return false;
    }

    private Object hostTable() throws Exception {
        Object host = newTable.invoke(platform);
        set(host, "write", function(a -> {
            System.out.println(a[0]);
            return null;
        }));
        set(host, "read", function(a -> {
            Path file = root.resolve((String) a[0]);
            return Files.isRegularFile(file) ? Files.readString(file) : null;
        }));
        set(host, "exists", function(a -> Files.exists(root.resolve((String) a[0]))));
        set(host, "readGameFile", function(a -> Files.readString(Path.of(System.getProperty("pz.home"), (String) a[0]))));
        set(host, "gameFileExists", function(a -> Files.exists(Path.of(System.getProperty("pz.home"), (String) a[0]))));
        set(host, "files", function(a -> list(files((String) a[0], (String) a[1]))));
        set(host, "load", function(a -> compileOrError((String) a[0], (String) a[1], a[2])));
        set(host, "globals", function(a -> globals((String) a[0], (String) a[1])));
        set(host, "unnamedFunctions", function(a -> unnamedFunctions((String) a[0], (String) a[1])));
        set(host, "signatures", function(a -> signatures((String) a[0], (String) a[1])));
        set(host, "isAssignable", function(a -> gameClass((String) a[0]).isAssignableFrom(gameClass((String) a[1]))));
        set(host, "gameFunctions", function(a -> gameFunctions()));
        set(host, "hasField", function(a -> hasField((String) a[0], (String) a[1])));
        set(host, "float32", function(a -> (double) ((Double) a[0]).floatValue()));
        set(host, "classMentions", function(a -> classMentions((String) a[0], (String) a[1])));
        return host;
    }

    private Object load(String file, Object env) throws Exception {
        return compile.invoke(null, Files.readString(root.resolve(file)), file, env);
    }

    /** The compiled chunk, or the compiler's message as a string. */
    private Object compileOrError(String source, String name, Object env) throws Exception {
        try {
            return compile.invoke(null, source, name, env);
        } catch (InvocationTargetException e) {
            return String.valueOf(e.getCause().getMessage());
        }
    }

    private List<String> files(String dir, String suffix) throws Exception {
        Path start = root.resolve(dir);
        if (!Files.isDirectory(start)) {
            return List.of();
        }
        try (Stream<Path> walk = Files.walk(start)) {
            return walk.filter(Files::isRegularFile)
                .map(p -> root.relativize(p).toString().replace('\\', '/'))
                .filter(p -> p.endsWith(suffix)).sorted().toList();
        }
    }

    /** Global names a source reads or writes, from its compiled code: { { name, line, write }, ... }. */
    private Object globals(String source, String name) throws Exception {
        Object closure = compile.invoke(null, source, name, newTable.invoke(platform));
        List<Object> found = new ArrayList<>();
        collectGlobals(closure.getClass().getField("prototype").get(closure), found);
        return list(found);
    }

    private void collectGlobals(Object prototype, List<Object> found) throws Exception {
        Class<?> type = prototype.getClass();
        int[] code = (int[]) type.getField("code").get(prototype);
        int[] lines = (int[]) type.getField("lines").get(prototype);
        Object[] constants = (Object[]) type.getField("constants").get(prototype);
        for (int i = 0; i < code.length; i++) {
            int op = code[i] & 63;
            if (op == OP_GETGLOBAL || op == OP_SETGLOBAL) {
                Object entry = newTable.invoke(platform);
                set(entry, "name", constants[code[i] >>> 14]);
                set(entry, "line", lines != null && i < lines.length ? (double) lines[i] : 0.0);
                set(entry, "write", op == OP_SETGLOBAL);
                found.add(entry);
            }
        }
        Object[] inner = (Object[]) type.getField("prototypes").get(prototype);
        if (inner != null) {
            for (Object child : inner) {
                collectGlobals(child, found);
            }
        }
    }

    /** Lines of functions the compiler gave no name. When one fails, the game loses the error message. */
    private Object unnamedFunctions(String source, String name) throws Exception {
        Object closure = compile.invoke(null, source, name, newTable.invoke(platform));
        List<Object> found = new ArrayList<>();
        collectUnnamed(closure.getClass().getField("prototype").get(closure), found);
        return list(found);
    }

    private void collectUnnamed(Object prototype, List<Object> found) throws Exception {
        Object[] inner = (Object[]) prototype.getClass().getField("prototypes").get(prototype);
        if (inner == null) {
            return;
        }
        for (Object child : inner) {
            if (child.getClass().getField("name").get(child) == null) {
                found.add((double) ((int[]) child.getClass().getField("lines").get(child))[0]);
            }
            collectUnnamed(child, found);
        }
    }

    /** Parameter types of every public method with this name: { { "int", "java.lang.String" }, ... }. */
    private Object signatures(String className, String method) throws Exception {
        List<Object> found = new ArrayList<>();
        for (Method m : gameClass(className).getMethods()) {
            if (m.getName().equals(method) && !m.isBridge()) {
                List<String> types = new ArrayList<>();
                for (Class<?> p : m.getParameterTypes()) {
                    types.add(p.getName());
                }
                found.add(list(types));
            }
        }
        return list(found);
    }

    /** Names of the functions the game itself puts into the global Lua table. */
    private Object gameFunctions() throws Exception {
        TreeSet<String> names = new TreeSet<>();
        for (Method m : gameClass("zombie.Lua.LuaManager$GlobalObject").getMethods()) {
            for (Annotation a : m.getAnnotations()) {
                if (a.annotationType().getSimpleName().equals("LuaMethod")
                    && Boolean.TRUE.equals(a.annotationType().getMethod("global").invoke(a))) {
                    names.add((String) a.annotationType().getMethod("name").invoke(a));
                }
            }
        }
        return list(new ArrayList<>(names));
    }

    /** True when the class has a public static field with this name, as Lua sees it: CharacterStat.PAIN. */
    private boolean hasField(String className, String name) throws Exception {
        for (Field field : gameClass(className).getFields()) {
            if (field.getName().equals(name) && Modifier.isStatic(field.getModifiers())) {
                return true;
            }
        }
        return false;
    }

    /** True when the class file holds exactly this string as a constant. Used to check event names. */
    private boolean classMentions(String className, String text) throws Exception {
        byte[] wanted = text.getBytes(StandardCharsets.UTF_8);
        byte[] entry = new byte[wanted.length + 3];
        entry[0] = 1;
        entry[1] = (byte) (wanted.length >> 8);
        entry[2] = (byte) wanted.length;
        System.arraycopy(wanted, 0, entry, 3, wanted.length);
        try (InputStream in = ClassLoader.getSystemResourceAsStream(className.replace('.', '/') + ".class")) {
            String haystack = new String(in.readAllBytes(), StandardCharsets.ISO_8859_1);
            return haystack.contains(new String(entry, StandardCharsets.ISO_8859_1));
        }
    }

    /** Looks a game class up without running its static initialiser. */
    private static Class<?> gameClass(String name) throws ClassNotFoundException {
        return Class.forName(name, false, ClassLoader.getSystemClassLoader());
    }

    private void set(Object table, Object key, Object value) throws Exception {
        rawset.invoke(table, key, value);
    }

    private Object list(List<?> values) throws Exception {
        Object table = newTable.invoke(platform);
        for (int i = 0; i < values.size(); i++) {
            set(table, (double) (i + 1), values.get(i));
        }
        return table;
    }

    private Object function(HostFunction body) {
        InvocationHandler handler = (proxy, method, args) -> {
            if (method.getDeclaringClass() == Object.class) {
                return switch (method.getName()) {
                    case "hashCode" -> System.identityHashCode(proxy);
                    case "equals" -> proxy == args[0];
                    default -> "host function";
                };
            }
            Object[] values = new Object[Math.max(3, (Integer) args[1])];
            for (int i = 0; i < (Integer) args[1]; i++) {
                values[i] = frameGet.invoke(args[0], i);
            }
            try {
                framePush.invoke(args[0], body.call(values));
            } catch (InvocationTargetException e) {
                throw new RuntimeException(e.getCause());
            } catch (Exception e) {
                throw new RuntimeException(e);
            }
            return 1;
        };
        return Proxy.newProxyInstance(getClass().getClassLoader(), new Class<?>[] {functionType}, handler);
    }
}
