/// User-facing and system-prompt privacy lines (local-first, honest about optional network).
class PrivacyPolicyCopy {
  const PrivacyPolicyCopy._();

  /// Short line for assistant system prompts.
  static const systemPromptLine =
      'By default you run on the device. Optional cloud chat, remote LAN '
      'inference, Hugging Face model downloads, and configured MCP or web '
      'tools can send data off the device when the user enables or uses them. ';

  /// Onboarding and similar UI.
  static const onboardingBody =
      'By default, Nova runs chat on your device. Optional cloud or remote '
      'models, Hugging Face downloads, MCP connections, and some tools can send '
      'data off the device when you enable or use them.';

  /// Settings › About privacy subtitle.
  static const settingsSubtitle =
      'Local-first by default. Cloud, remote, downloads, and some tools can '
      'send data off-device when you use them.';

  /// README-style one-liner.
  static const readmeLead =
      'Nova is local-first: chat runs on your device by default. Optional cloud '
      'or remote models, Hugging Face downloads, MCP, and some tools can send '
      'data off the device when you enable or use them.';

  /// Beginner onboarding welcome hero (two lines).
  static const welcomeSubtitle =
      'Your private, local-first assistant.\n'
      'Chat runs on your device by default.';

  /// Docs site / AGENTS overview (markdown).
  static const docsLead = readmeLead;
}
