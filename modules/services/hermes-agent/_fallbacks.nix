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
  ollama = model: [
    {
      provider = "custom";
      inherit model;
      base_url = "http://macmini.home:11434/v1";
    }
  ];
  # Each mac-hermes profile falls back to the DeepSeek model it does not lead with in _models.nix.
  pro = "deepseek-v4-pro:cloud";
  flash = "deepseek-v4.1-flash:cloud";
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
  # Personal machine: every profile stays on DeepSeek through the M4's Ollama, never a work subscription.
  mac-hermes = {
    default = ollama pro;
    librarian = ollama flash;
    coordinator = ollama flash;
    programmer = ollama pro;
    reviewer = ollama flash;
    qa = ollama pro;
    research = ollama flash;
    assistant = ollama pro;
    livia = ollama pro;
    librarian-livia = ollama flash;
    home-automator = ollama flash;
  };
}
