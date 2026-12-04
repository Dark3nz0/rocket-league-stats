package com.thursdayrl.repository;

import com.thursdayrl.domain.KnownBotName;
import org.springframework.data.jpa.repository.JpaRepository;

public interface KnownBotNameRepository extends JpaRepository<KnownBotName, Long> {
    boolean existsByNameIgnoreCase(String name);
}
