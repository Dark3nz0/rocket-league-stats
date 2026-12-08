package com.thursdayrl.repository;

import com.thursdayrl.domain.Match;
import java.time.LocalDate;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;

public interface MatchRepository extends JpaRepository<Match, Long>, JpaSpecificationExecutor<Match> {
    boolean existsByExternalMatchId(String externalMatchId);
    java.util.Optional<com.thursdayrl.domain.Match> findByExternalMatchId(String externalMatchId);

    /** All filters optional. */
    static Specification<Match> filter(LocalDate from, LocalDate to, boolean finalsOnly) {
        return (root, query, cb) -> {
            var p = cb.conjunction();
            if (from != null) p = cb.and(p, cb.greaterThanOrEqualTo(root.get("playedOn"), from));
            if (to != null) p = cb.and(p, cb.lessThanOrEqualTo(root.get("playedOn"), to));
            if (finalsOnly) p = cb.and(p, cb.isTrue(root.get("finalMatch")));
            return p;
        };
    }
}
