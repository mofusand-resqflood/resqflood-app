// ResQFlood | Resident | Nearby: flooded road words in BM and EN (RQF-341)
import 'package:flutter/widgets.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../l10n/app_localizations_en.dart';
import '../../../../models/road_status.dart';
import '../../../../services/blocked_road_service.dart';

/// Texts in the app language. English when no language is set up (tests).
AppLocalizations floodTexts(BuildContext context) =>
    AppLocalizations.of(context) ?? AppLocalizationsEn();

extension FloodLabels on AppLocalizations {
  String tier(PassabilityTier value) => switch (value) {
    PassabilityTier.closedAll => floodTierClosedAll,
    PassabilityTier.closedLight => floodTierClosedLight,
    PassabilityTier.oneLane => floodTierOneLane,
    PassabilityTier.passable => floodTierPassable,
  };

  String tierCount(PassabilityTier value) => switch (value) {
    PassabilityTier.closedAll => floodCountClosedAll,
    PassabilityTier.closedLight => floodCountClosedLight,
    PassabilityTier.oneLane => floodCountOneLane,
    PassabilityTier.passable => floodCountReceded,
  };

  String type(FloodType value) => switch (value) {
    FloodType.flashFlood => floodTypeFlash,
    FloodType.riverOverflow => floodTypeRiver,
    FloodType.tidalFlood => floodTypeTidal,
    FloodType.standingWater => floodTypeStanding,
  };

  String trend(WaterTrend value) => switch (value) {
    WaterTrend.rising => floodTrendRising,
    WaterTrend.stable => floodTrendStable,
    WaterTrend.receding => floodTrendReceding,
  };

  String depth(DepthTier value) => switch (value) {
    DepthTier.ankle => floodDepthAnkle,
    DepthTier.knee => floodDepthKnee,
    DepthTier.waist => floodDepthWaist,
    DepthTier.aboveWaist => floodDepthAboveWaist,
  };

  String category(RoadCategory value) => switch (value) {
    RoadCategory.federal => floodCategoryFederal,
    RoadCategory.state => floodCategoryState,
  };

  String stage(FloodStage value) => switch (value) {
    FloodStage.activeFlood => floodStageActive,
    FloodStage.monitoring => floodStageMonitoring,
    FloodStage.receding => floodStageReceding,
    FloodStage.reopened => floodStageReopened,
  };

  String source(RoadSourceType value) => switch (value) {
    RoadSourceType.officialJkr => floodSourceOfficial,
    RoadSourceType.responderVerified => floodSourceResponder,
    RoadSourceType.residentPending => floodSourceResident,
  };

  /// "Knee (40 cm)", or null when it is not known.
  String? depthOf(FloodRoadInfo flood) {
    final tier = flood.depth;
    final cm = flood.depthCm;
    if (tier == null) return cm == null ? null : '$cm cm';
    return cm == null ? depth(tier) : '${depth(tier)} ($cm cm)';
  }

  /// The detour text, named official only when it comes from JKR.
  String? detourOf(FloodRoadInfo flood) {
    final detour = flood.detourNote;
    if (detour == null) return null;
    return flood.source == RoadSourceType.officialJkr
        ? floodOfficialDetour(detour)
        : floodDetour(detour);
  }
}

/// What the resident reads after an answer.
String roadVoteText(AppLocalizations t, RoadVoteResult result) =>
    switch (result) {
      RoadVoteResult.counted => t.floodVoteThanks,
      RoadVoteResult.savedOffline => t.floodVoteOffline,
      RoadVoteResult.alreadyVoted => t.floodVoteAlready,
      RoadVoteResult.roadUpdated => t.floodVoteUpdated,
      RoadVoteResult.refused => t.floodVoteFailed,
    };
