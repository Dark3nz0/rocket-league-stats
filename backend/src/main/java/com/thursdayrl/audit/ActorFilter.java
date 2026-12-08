package com.thursdayrl.audit;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

/** Records who/where for every API call: access log line for writes, and origin stored with audit rows. */
@Component
public class ActorFilter extends OncePerRequestFilter {
    private static final Logger ACCESS = LoggerFactory.getLogger("access");

    @Override
    protected void doFilterInternal(HttpServletRequest req, HttpServletResponse res, FilterChain chain)
            throws ServletException, IOException {
        String origin = ("ip=" + req.getRemoteAddr()
                + (req.getHeader("X-Forwarded-For") != null ? " xff=" + req.getHeader("X-Forwarded-For") : "")
                + (req.getHeader("User-Agent") != null ? " ua=" + req.getHeader("User-Agent") : ""));
        if (origin.length() > 300) origin = origin.substring(0, 300);
        Actor.set(req.getHeader("X-Actor"), origin);
        try {
            chain.doFilter(req, res);
        } finally {
            if (!"GET".equals(req.getMethod()) || res.getStatus() >= 400) {
                ACCESS.info("{} {} -> {} actor={} {}", req.getMethod(), req.getRequestURI(), res.getStatus(),
                        Actor.get(), Actor.origin());
            }
            Actor.clear();
        }
    }
}
