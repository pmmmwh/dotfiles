-- Pi reports --agent-dir when it runs in a profile other than its default, which the built-in pi rule does not match.
-- pi-claude-code reads PI_CLAUDE_CODE_CONFIG_DIR to pick the Claude login, so a resumed session has to keep it.
-- The directory and variable follow profile_dir and extra_env for pi in agents/profiles.toml.
rex.set("resume.trust.pi_profiles", {
  command = { "pi", "--agent-dir", rex.match.under("~/.pi/profiles"), "--session", rex.match.uuid },
  env = { PI_CLAUDE_CODE_CONFIG_DIR = "keep" },
})
