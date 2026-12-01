let
  codex = model: {
    provider = "openai-codex";
    default = model;
  };
  claude = model: {
    provider = "claude-subscription-directsdk-experimental";
    default = model;
  };
  # The M4's Ollama daemon over the LAN; its cloud models run on Augusto's Ollama subscription.
  ollama = model: {
    provider = "custom";
    default = model;
    base_url = "http://macmini.home:11434/v1";
    context_length = 65536;
  };
  # Pro reads text only; Flash is multimodal (vision).
  pro = "deepseek-v4-pro:cloud";
  flash = "deepseek-v4.1-flash:cloud";
in rec {
  laptop = {
    default = codex "gpt-6-luna";
    librarian = codex "gpt-6-astra";
    coordinator = codex "gpt-6-astra";
    programmer = claude "claude-opus-5-5[1m]";
    reviewer = codex "gpt-6-astra";
    qa = claude "claude-sonnet-5-5[1m]";
    research = claude "claude-opus-5-5[1m]";
    assistant = claude "claude-sonnet-5-5[1m]";
  };
  # Personal machine: every profile stays on DeepSeek through the M4's Ollama, never a work subscription.
  mac-hermes = {
    default = ollama flash;
    librarian = ollama pro;
    coordinator = ollama pro;
    programmer = ollama flash;
    reviewer = ollama pro;
    qa = ollama flash;
    research = ollama pro;
    assistant = ollama flash;
    livia = ollama flash;
    librarian-livia = ollama pro;
    home-automator = ollama pro;
  };
}
