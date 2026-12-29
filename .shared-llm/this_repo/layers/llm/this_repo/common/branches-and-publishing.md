## Testing and publishing

Use a branch in its own worktree. Run `task build` before `task test`. Task builds in Docker. QEMU needs `/dev/kvm`. One pass per boot case is enough. Inspect the serial log when a boot fails. A change to the installer also needs the matching tests in `ec2-install-boot`.

Use local tests. Only use AWS when the owner asks for AWS in the current session. Keep credentials, account numbers, private hosts and personal details out of the public repository.

The GitHub workflow publishes public images on `main`. Ask the owner before each merge to `main`. Never run `task push` or publish images from a workstation.

## Updating the guides

Edit the repository layers and recipes under `.shared-llm/this_repo/`. Run `just update` in the configured `llm-config-setup` kit. Commit the sources and the generated `AGENTS.md` and `CLAUDE.md` together. The kit manages `.shared-llm/public/` locally.
