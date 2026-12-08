package com.thursdayrl.audit;

/** Who is making the current request (header X-Actor); stored as changed_by in the audit log. */
public final class Actor {
    private static final ThreadLocal<String> CURRENT = new ThreadLocal<>();
    private Actor() {}
    public static String get() { return CURRENT.get(); }
    static void set(String who) { if (who == null || who.isBlank()) CURRENT.remove(); else CURRENT.set(who.trim()); }
    static void clear() { CURRENT.remove(); }
}
