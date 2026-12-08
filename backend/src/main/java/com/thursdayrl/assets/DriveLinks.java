package com.thursdayrl.assets;

import java.util.regex.Matcher;
import java.util.regex.Pattern;

/** Turns a Google Drive "share" link into a direct link; every other link is returned unchanged (AS-2). */
public final class DriveLinks {
    private static final Pattern FILE = Pattern.compile("https?://drive\\.google\\.com/file/d/([\\w-]+)(?:/[^?#]*)?(?:[?#].*)?");
    private static final Pattern OPEN = Pattern.compile("https?://drive\\.google\\.com/(?:open|uc)\\?(?:.*&)?id=([\\w-]+).*");
    private DriveLinks() {}

    public static String direct(String url) {
        for (Pattern p : new Pattern[] {FILE, OPEN}) {
            Matcher m = p.matcher(url);
            if (m.matches()) return "https://drive.google.com/uc?export=view&id=" + m.group(1);
        }
        return url;
    }
}
