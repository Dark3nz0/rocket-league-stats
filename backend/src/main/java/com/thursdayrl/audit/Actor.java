package com.thursdayrl.audit;

/** Who and where the current request comes from: header X-Actor and the client address/user agent. */
public final class Actor {
    private static final ThreadLocal<String> CURRENT = new ThreadLocal<>();
    private static final ThreadLocal<String> ORIGIN = new ThreadLocal<>();
    private Actor() {}
    public static String get() { return CURRENT.get(); }
    /** e.g. "ip=192.168.1.20 xff=10.0.0.5 ua=curl/8.4"; stored as changed_from. */
    public static String origin() { return ORIGIN.get(); }
    static void set(String who, String origin) {
        if (who == null || who.isBlank()) CURRENT.remove(); else CURRENT.set(who.trim());
        if (origin == null) ORIGIN.remove(); else ORIGIN.set(origin);
    }
    static void clear() { CURRENT.remove(); ORIGIN.remove(); }
}
