'use strict'

/**
 * Jest reporter that fails the run when Jest finds no test files.
 *
 * Heft runs Jest with passWithNoTests: true and does not let the project turn it off, so
 * "No tests found, exiting with code 0" is a green build. That hid a broken testMatch on
 * Windows paths with a folder that starts with a dot. An error thrown here makes
 * "heft test" and "npm run build" fail.
 */
class RequireTestsReporter {
  onRunComplete(_testContexts, results) {
    if (results.numTotalTestSuites === 0) {
      throw new Error(
        'Jest found no test files. Check "testMatch" and "roots" in config/jest.config.json ' +
          'and that the TypeScript build wrote *.test.js files to lib-commonjs.'
      )
    }
  }
}

module.exports = RequireTestsReporter
