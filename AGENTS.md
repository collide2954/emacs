# Rules for agents

- Never change the source of Emacs directly, on any branch. Each change is one patch file in `patches`, with its line in
  `patches/series`. `README.md` says how to add one.
- `source.sh` writes the patched source. Do not commit that source anywhere.
- Send nothing upstream. GNU Emacs does not accept contributions, bug reports or plans from language models.
- Push only after the series applies, the build finishes and the tests pass.
