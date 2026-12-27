# SUSFS 2.4.0 source snapshot

- Upstream: https://gitlab.com/simonpunk/susfs4ksu
- Commit: `ec03d0c73b821afa1d5037d6d493216f59744fcb`
- Source archive SHA-256: `6621ea8e35873eccf3e8091c5920d09296db08257a9be4a2e07b056253fafe3f`
- Files here are copied from `kernel_patches/fs` and `kernel_patches/include/linux`.
- `baseline/susfs.patch` is the 6.6 kernel patch from `kernel_patches/50_add_susfs_in_gki-android15-6.6.patch`, with only the OnePlus `show_smap` context line adapted from `vma_data_pages` to `vma_pages`. Re-apply it with `git apply --whitespace=nowarn`.

The kernel-side implementation and the FinaSU-side interface are a matched pair. Update both together after reading FinaSU's `docs/susfs-kernel-contract.md` and running its upstream checker; do not mix a different SUSFS revision.
