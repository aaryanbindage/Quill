"use strict";
// The compiler wrapper is shared with next-quill. Published packages carry a copy
// (scripts/vendor.js writes lib/shared.js); inside the Quill repository it is read in place.
try {
  module.exports = require("./shared.js");
} catch (e) {
  if (e.code !== "MODULE_NOT_FOUND") throw e;
  module.exports = require("../../next-quill/lib/compile.js");
}
