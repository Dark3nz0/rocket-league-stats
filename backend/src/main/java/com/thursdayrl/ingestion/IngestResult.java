package com.thursdayrl.ingestion;

import com.thursdayrl.champions.ChampionshipService.CrownResult;
import com.thursdayrl.domain.Match;

/** crowning is null unless the match was a final. */
public record IngestResult(Match match, CrownResult crowning) {}
