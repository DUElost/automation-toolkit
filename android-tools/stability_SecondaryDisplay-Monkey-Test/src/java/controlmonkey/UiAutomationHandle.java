package controlmonkey;

/** Opaque holder for the reflected platform UiAutomation instance (kept out of pure-Java State's imports). */
final class UiAutomationHandle {
    final Object automation;

    UiAutomationHandle(Object automation) {
        this.automation = automation;
    }
}
