package com.thursdayrl.config;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.List;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.web.filter.OncePerRequestFilter;

/**
 * Shared service tokens for machine clients (the Discord bot, the phone page) until real login exists (C-8).
 * A request with "Authorization: Bearer <token>" is authenticated with the role of the token it matches:
 * app.auth.service-token = EDITOR (read and write), app.auth.capture-token = CAPTURER (read, and create or confirm
 * matches through drafts), app.auth.readonly-token = VIEWER (read only), app.auth.admin-token = ADMIN (also /admin; for maintenance scripts only, never give it to a bot). Any other request is untouched,
 * so Basic auth keeps working. Only used when app.auth.enabled=true; with auth off everything is open anyway.
 */
public class ServiceTokenFilter extends OncePerRequestFilter {
    private record Entry(byte[] token, String role) {}

    private final List<Entry> entries = new java.util.ArrayList<>();

    /** Adds a token for a role (blank tokens are ignored, so an unset variable grants nothing). */
    public ServiceTokenFilter with(String token, String role) {
        if (token != null && !token.isBlank()) entries.add(new Entry(token.getBytes(StandardCharsets.UTF_8), role));
        return this;
    }

    public boolean isEmpty() { return entries.isEmpty(); }

    @Override
    protected void doFilterInternal(HttpServletRequest req, HttpServletResponse res, FilterChain chain)
            throws ServletException, IOException {
        String h = req.getHeader("Authorization");
        if (h != null && h.startsWith("Bearer ")) {
            byte[] given = h.substring(7).trim().getBytes(StandardCharsets.UTF_8);
            for (Entry e : entries) {
                if (MessageDigest.isEqual(given, e.token())) {
                    SecurityContextHolder.getContext().setAuthentication(new UsernamePasswordAuthenticationToken(
                            "service-token-" + e.role().toLowerCase(), null, List.of(new SimpleGrantedAuthority("ROLE_" + e.role()))));
                    break;
                }
            }
        }
        chain.doFilter(req, res);
    }
}
