package controlmonkey;

/** Host-JVM test entry point: no Android framework classes are required. */
public final class HostTests {
    public static void main(String[] args) {
        SelfTestCore.run();
        System.out.println("HOST_TESTS_OK checks=" + SelfTestCore.passed);
    }
}
