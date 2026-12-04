package com.thursdayrl.repository;

import com.thursdayrl.domain.TeamName;
import java.util.List;
import org.springframework.data.jpa.repository.JpaRepository;

public interface TeamNameRepository extends JpaRepository<TeamName, Long> {
    List<TeamName> findByNameIgnoreCase(String name);
}
