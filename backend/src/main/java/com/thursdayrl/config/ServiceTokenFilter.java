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
 * Shared service token for machine clients (the Discord bot, the phone page) until real login exists (C-8).
 * A request with "Authorization: Bearer <token>" that matches app.auth.service-token is authenticated as the
 * service with the EDITOR role (read and write, never /admin). Any other request is untouched, so Basic auth keeps
 * working. Only used when app.auth.enabled=true; with auth off everything is open anyway.
 */
public class ServiceTokenFilter extends OncePerRequestFilter {
    private final byte[] expected;

    public ServiceTokenFilter(String token) { this.expected = token.getBytes(StandardCharsets.UTF_8); }

    @Override
    protected void doFilterInternal(HttpServletRequest req, HttpServletResponse res, FilterChain chain)
            throws ServletException, IOException {
        String h = req.getHeader("Authorization");
        if (h != null && h.startsWith("Bearer ")) {
            byte[] given = h.substring(7).trim().getBytes(StandardCharsets.UTF_8);
            if (MessageDigest.isEqual(given, expected)) {
                SecurityContextHolder.getContext().setAuthentication(new UsernamePasswordAuthenticationToken(
                        "service-token", null, List.of(new SimpleGrantedAuthority("ROLE_EDITOR"))));
            }
        }
        chain.doFilter(req, res);
    }
}
