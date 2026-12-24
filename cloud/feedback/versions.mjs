// The number of a round of the feedback document, and the id of one of its tests: SemVer, written
// with two numbers when the patch is zero (`1.0`, `1.0.1`, `1.0-01`). One source for the Worker,
// the transfer service and the reader (scripts/feedback-read.mjs). A module of its own, with no
// imports, because the Worker cannot load feedback-transfer.mjs, which needs node:crypto.
// Author: Rocco Casadei, a.k.a. Roccobot
export const versionPattern=/^\d+\.\d+(?:\.\d+)?$/;
// Whether the product never used SlimVer, as `semver_only` in feedback_profiles.py: a version of two
// numbers is then SemVer with the patch left out (1.1 is 1.1.0, before 1.2.0).
export const semverOnly=true;
export const testIdPattern=new RegExp('^(?:'+versionPattern.source.slice(1,-1)+')-\\d+$');
// Rounds this scheme accepts and refuses, for the shared tests (feedback-transfer-test.mjs,
// worker-test.mjs); the first refused one is the invalid round they send.
export const roundExamples={valid:['1.0','1.1','10.05','1.0.1','12.3.45'],invalid:['1','1.','1.0.0.0','v1.0.0','1.0.0-beta','','1.0 ']};
