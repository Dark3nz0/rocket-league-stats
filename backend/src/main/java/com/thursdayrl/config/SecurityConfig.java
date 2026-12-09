package com.thursdayrl.config;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpMethod;
import org.springframework.security.config.Customizer;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configurers.AbstractHttpConfigurer;
import org.springframework.security.web.SecurityFilterChain;

/**
 * Dormant RBAC. With app.auth.enabled=false everything is open (local/on-prem LAN).
 * With true: reads need VIEWER+, writes EDITOR+, /api/v1/admin/** ADMIN.
 * A shared service token (app.auth.service-token, env APP_SERVICE_TOKEN) lets the bot and the phone page in as EDITOR.
 * TODO(auth task): plug in JWT login + resource-server; roles come from user_roles.
 */
@Configuration
public class SecurityConfig {

    @Bean
    SecurityFilterChain filterChain(HttpSecurity http,
                                    @Value("${app.auth.enabled:false}") boolean authEnabled,
                                    @Value("${app.auth.service-token:}") String serviceToken) throws Exception {
        http.csrf(AbstractHttpConfigurer::disable);
        if (!authEnabled) {
            http.authorizeHttpRequests(a -> a.anyRequest().permitAll());
        } else {
            http.authorizeHttpRequests(a -> a
                    .requestMatchers("/swagger-ui/**", "/swagger-ui.html", "/v3/api-docs/**", "/actuator/health").permitAll()
                    .requestMatchers("/api/v1/admin/**").hasRole("ADMIN")
                    .requestMatchers(HttpMethod.GET, "/api/v1/**").hasAnyRole("VIEWER", "EDITOR", "ADMIN")
                    .requestMatchers("/api/v1/**").hasAnyRole("EDITOR", "ADMIN")
                    .anyRequest().denyAll())
                .httpBasic(Customizer.withDefaults());
            if (!serviceToken.isBlank()) {
                http.addFilterBefore(new ServiceTokenFilter(serviceToken),
                        org.springframework.security.web.authentication.www.BasicAuthenticationFilter.class);
            }
        }
        return http.build();
    }
}
