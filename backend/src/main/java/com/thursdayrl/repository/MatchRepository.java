package com.thursdayrl.repository;

import com.thursdayrl.domain.Match;
import java.time.LocalDate;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface MatchRepository extends JpaRepository<Match, Long> {
    boolean existsByExternalMatchId(String externalMatchId);

    @Query("select m from Match m where (:from is null or m.playedOn >= :from) and (:to is null or m.playedOn <= :to)"
            + " and (:finalsOnly = false or m.finalMatch = true)")
    Page<Match> search(@Param("from") LocalDate from, @Param("to") LocalDate to,
                       @Param("finalsOnly") boolean finalsOnly, Pageable pageable);
}
