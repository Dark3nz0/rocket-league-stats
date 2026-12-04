package com.thursdayrl.repository;

import com.thursdayrl.domain.GameMode;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;

public interface GameModeRepository extends JpaRepository<GameMode, Short> {
    Optional<GameMode> findByCode(String code);
}
