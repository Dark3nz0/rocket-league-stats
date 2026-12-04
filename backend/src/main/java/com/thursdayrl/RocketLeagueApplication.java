package com.thursdayrl;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.context.properties.ConfigurationPropertiesScan;

@SpringBootApplication
@ConfigurationPropertiesScan
public class RocketLeagueApplication {
    public static void main(String[] args) {
        SpringApplication.run(RocketLeagueApplication.class, args);
    }
}
