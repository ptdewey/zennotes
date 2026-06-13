# ZenNotes Nix flake

Out-of-tree Nix flake for packaging [ZenNotes](https://github.com/ZenNotes/zennotes).

This flake intentionally does **not** use `flake-utils`.

## Outputs

```sh
nix build .#zennotes          # self-hosted Go server with embedded web UI
nix build .#desktop           # Electron desktop app

nix run .#zennotes
nix run .#desktop
```

Aliases:

- `.#default` and `.#server` point at the server package
- `.#zennotes-desktop` points at the desktop package

## Updating ZenNotes

Edit `flake.nix`:

```nix
zennotesVersion = "2.3.0";
zennotesRev = "ba98a6d2";
```

Then update the `fetchFromGitHub` source hash by temporarily setting it to `lib.fakeHash`, or with:

```sh
nix store prefetch-file --unpack --json \
  https://github.com/ZenNotes/zennotes/archive/<rev>.tar.gz
```

If `package-lock.json` or `apps/server/go.sum` changed upstream, the fixed-output hashes in `package.nix` may also need to be refreshed:

- `npmDepsHash`
- `goVendorHash`

The usual Nix workflow is to set the relevant hash to `lib.fakeHash`, run the build, and replace it with the hash Nix reports.

