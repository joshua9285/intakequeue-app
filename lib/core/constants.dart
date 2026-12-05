/// Text and values shared by many screens.
class AppText {
  const AppText._();

  static const appName = 'IntakeQueue';
  static const fullTitle = 'Integrated Queue Management and Barangay Health Service Mapping System';
  static const siteName = 'Rural Health Unit of Luisiana, Laguna';

  /// Must appear on every prediction output (AGENTS.md, Chapter I Definitions).
  static const simulatedLabel = 'Simulated data · possible trend for staff review · not a diagnosis';

  /// The same warning for a trend worked out from the pilot records (real, staff-entered diagnosis categories).
  static const pilotTrendLabel = 'Pilot records · possible trend for staff review · not a diagnosis';

  /// Closing line of the Help page.
  static const helpDisclaimer =
      'This is general information about the website, not medical advice. For anything about your health, or if you are unsure, ask the RHU staff.';

  /// Shown before any patient information is saved (RA 10173). Final wording is approved by the RHU.
  static const consentNotice =
      'IntakeQueue collects your name, birthdate, sex, barangay, contact number and guardian (for minors) '
      'only to schedule your visit and manage the queue at the Rural Health Unit of Luisiana. '
      'Your information is kept private under the Data Privacy Act of 2012 (RA 10173). '
      'Only authorized RHU staff can see it. You may ask to correct, get a copy of, or delete your data '
      'from your account at any time.';
}
