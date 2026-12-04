package com.thursdayrl;

import io.swagger.v3.oas.annotations.OpenAPIDefinition;
import io.swagger.v3.oas.annotations.info.Info;
import io.swagger.v3.oas.annotations.servers.Server;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.context.properties.ConfigurationPropertiesScan;

@OpenAPIDefinition(
        info = @Info(title = "Rocket League Tracker API", version = "1.0.0",
                description = "Technology-neutral contract. Exported to spec/openapi.yaml; every implementation must conform."),
        servers = @Server(url = "/"))
@SpringBootApplication
@ConfigurationPropertiesScan
public class RocketLeagueApplication {
    public static void main(String[] args) {
        SpringApplication.run(RocketLeagueApplication.class, args);
    }
}
