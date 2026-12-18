let
  codex = model: [
    {
      provider = "openai-codex";
      inherit model;
    }
  ];
  claude = model: [
    {
      provider = "claude-subscription-directsdk-experimental";
      inherit model;
    }
  ];
in rec {
  laptop = {
    default = claude "claude-sonnet-5-5[1m]";
    librarian = claude "claude-fable-5-2[1m]";
    coordinator = claude "claude-fable-5-2[1m]";
    programmer = codex "gpt-6.1-sol";
    reviewer = claude "claude-fable-5-2[1m]";
    qa = codex "gpt-6-astra";
    research = codex "gpt-6.1-sol";
    assistant = codex "gpt-6-astra";
  };
  # Personal machine: every profile runs DeepSeek Flash through the M4's Ollama, with no other model to fall back to.
  mac-hermes = {
    default = [];
    librarian = [];
    coordinator = [];
    programmer = [];
    reviewer = [];
    qa = [];
    research = [];
    assistant = [];
    livia = [];
    librarian-livia = [];
    home-automator = [];
  };
}
