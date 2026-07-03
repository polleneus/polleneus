# client-ios I1a — scaffold, CI, identity hygiene — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The first half of milestone I1 (kickoff spec §6, pre-agreed split): a building, testing,
CI-gated `client-ios/` Xcode project with the copy-law gate and the identity-hygiene gate live —
no tokens/mock/Home yet (that is I1b).

**Architecture:** A hand-written minimal `project.pbxproj` (objectVersion 77, file-system-synchronized
groups — no project-generator dependency), one app target + one hosted unit-test target, Swift 6
language mode, iOS 26.0 floor (IQ1 as signed off). Gates are a Swift Testing mirror of Android's
`CopyLawTest` plus a public-safe shell grep for identity-leak patterns; both run locally and in a new
`client-ios` job in `.github/workflows/ci.yml`.

**Tech Stack:** SwiftUI, Swift Testing, xcodebuild + iOS Simulator (Xcode 26.2 pinned), GitHub Actions
`macos-26` runner. Zero third-party dependencies (kickoff spec ID2).

**Spec anchors:** kickoff spec (`docs/superpowers/specs/2026-07-03-phase-i-ios-client-kickoff.md`)
§6 I1 DoD, ID2 (Swift 6 / no deps), ID5+IQ1 (iOS 26 floor), ID6 (identity hygiene), IQ6 rule-until-answered
("hardware-backed" wording; Android-parity banned list). Android reference:
`client/app/src/test/java/com/polleneus/client/CopyLawTest.kt` (the gate being mirrored).

**Identity rule for every step:** nothing committed may identify the machine or the person — Task 1's
gate enforces the known leak **vectors** (team-id spellings, Xcode header stamps, absolute home paths,
user-state dirs, runtime-derived local identifiers, non-UTF-8 evasion). That is narrower than ID6's
full letter (a raw un-keyed Team ID is not pattern-detectable; scope is client-ios/ only) — the
deltas are disclosed in the spec's amended ID6 and the PR body, and the reviewer still reads every diff.

---

### Task 1: Branch + identity-hygiene primitives (gitignore, neutral file header, hygiene gate)

**Files:**
- Create: `client-ios/.gitignore`
- Create: `client-ios/Polleneus.xcodeproj/xcshareddata/IDETemplateMacros.plist`
- Create: `client-ios/scripts/identity-hygiene.sh`

- [x] **Step 1: Create the working branch**

```bash
git checkout main && git pull
git checkout -b client-ios/i1a-scaffold
```

- [x] **Step 2: Write `client-ios/.gitignore`**

```gitignore
# Xcode user state — xcuserdata embeds the macOS username in its directory names (ID6)
xcuserdata/
*.xcuserstate
DerivedData/
build/

# local device-signing config (I4): the Apple team-id build setting lives here and ONLY here — never committed (ID6)
signing.local.xcconfig

.DS_Store
```

- [x] **Step 3: Write `client-ios/Polleneus.xcodeproj/xcshareddata/IDETemplateMacros.plist`**

Neutral `FILEHEADER` so Xcode never stamps the macOS account's full name into new files (ID6).
The value renders as `// polleneus client-ios (identity-neutral header — ID6)` after the template's
leading `//`.

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>FILEHEADER</key>
	<string> polleneus client-ios (identity-neutral header — ID6)</string>
</dict>
</plist>
```

- [x] **Step 4: Write `client-ios/scripts/identity-hygiene.sh`**

```sh
#!/bin/sh
# ID6 identity-hygiene gate (kickoff spec) — greps every tracked + untracked (non-ignored) file
# under client-ios/ for identity-leak patterns. Fails CLOSED: any hit fails the build. Runs in CI
# on every push and locally any time via: sh client-ios/scripts/identity-hygiene.sh
#
# What each pattern guards:
#   DEVELOPMENT_TEAM / DevelopmentTeam — an Apple Team ID resolves to the account holder's legal
#                                        name; device signing (I4) lives ONLY in the git-ignored
#                                        signing.local.xcconfig
#   "Created by "                      — Xcode's default file header stamps the macOS account's
#                                        full name; IDETemplateMacros.plist neutralizes it, this
#                                        catches any file that slipped in from elsewhere
#   /Users/                            — absolute home paths carry the machine username
#   xcuserdata / *.xcuserstate         — user-local Xcode state embeds the username in dir names
#
# The machine-specific literals themselves (username, account full name) are deliberately NOT
# written here — this file is public; the patterns above cover their leak vectors instead.
set -eu
cd "$(dirname "$0")/.."

# every pattern search excludes this script itself (it must name the patterns to grep for them)
self=':!scripts/identity-hygiene.sh'
status=0

for p in 'DEVELOPMENT_TEAM' 'DevelopmentTeam' 'Created by ' '/Users/'; do
  if git grep -nI --untracked -e "$p" -- . "$self"; then
    echo "identity-hygiene: banned pattern '$p' found (see above)" >&2
    status=1
  fi
done

if git ls-files | grep -e 'xcuserdata' -e '\.xcuserstate$'; then
  echo "identity-hygiene: user-local Xcode state must never be tracked" >&2
  status=1
fi

exit $status
```

- [x] **Step 5: Run the gate — expect PASS (exit 0) on the empty tree**

Run: `sh client-ios/scripts/identity-hygiene.sh; echo "exit=$?"`
Expected: no output except `exit=0`

- [x] **Step 6: Prove the gate BITES (a gate that cannot fail is false confidence)**

```bash
echo 'DEVELOPMENT_TEAM = ABCDE12345;' > client-ios/scratch-bite-test.txt
sh client-ios/scripts/identity-hygiene.sh; echo "exit=$?"
```
Expected: the hit printed, `identity-hygiene: banned pattern 'DEVELOPMENT_TEAM' found`, `exit=1`

```bash
rm client-ios/scratch-bite-test.txt
sh client-ios/scripts/identity-hygiene.sh; echo "exit=$?"
```
Expected: `exit=0`

- [x] **Step 7: Commit**

```bash
git add client-ios/.gitignore client-ios/Polleneus.xcodeproj/xcshareddata/IDETemplateMacros.plist client-ios/scripts/identity-hygiene.sh
git commit -m "client-ios: I1a — identity-hygiene primitives (gitignore, neutral file header, ID6 gate)"
```

---

### Task 2: Xcode project skeleton — app target, test target, shared scheme

**Files:**
- Create: `client-ios/Polleneus.xcodeproj/project.pbxproj`
- Create: `client-ios/Polleneus.xcodeproj/xcshareddata/xcschemes/Polleneus.xcscheme`
- Create: `client-ios/Polleneus/PolleneusApp.swift`
- Create: `client-ios/Polleneus/ContentView.swift`

The pbxproj is hand-written (objectVersion 77, `PBXFileSystemSynchronizedRootGroup`) — files added
under `Polleneus/` or `PolleneusTests/` join their target automatically, so this file should rarely
change again. No generator tool: adding one would be a build-time third-party dependency (ID2) for
zero recurring benefit.

Load-bearing settings, per spec: `PRODUCT_BUNDLE_IDENTIFIER = com.polleneus.client` ·
`IPHONEOS_DEPLOYMENT_TARGET = 26.0` (IQ1) · `SWIFT_VERSION = 6.0` (Swift 6 mode = strict concurrency,
ID2) · `CODE_SIGN_STYLE = Automatic` with **no `DEVELOPMENT_TEAM` anywhere** (ID6) ·
`TARGETED_DEVICE_FAMILY = 1` (iPhone only — iPad is a §3 non-goal).

- [x] **Step 1: Write `client-ios/Polleneus/PolleneusApp.swift`**

```swift
import SwiftUI

@main
struct PolleneusApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
```

- [x] **Step 2: Write `client-ios/Polleneus/ContentView.swift`**

```swift
import SwiftUI

/// I1a scaffold placeholder — Home (design system §5) lands in I1b with the ported
/// tokens and the mock controller behind it.
struct ContentView: View {
    var body: some View {
        VStack(spacing: 8) {
            Text("polleneus")
            Text("client-ios scaffold — I1a")
        }
    }
}
```

- [x] **Step 3: Write `client-ios/Polleneus.xcodeproj/project.pbxproj`**

```pbxproj
// !$*UTF8*$!
{
	archiveVersion = 1;
	classes = {
	};
	objectVersion = 77;
	objects = {

/* Begin PBXContainerItemProxy section */
		0C0E100000000000000000B1 /* PBXContainerItemProxy */ = {
			isa = PBXContainerItemProxy;
			containerPortal = 0C0E1000000000000000000A /* Project object */;
			proxyType = 1;
			remoteGlobalIDString = 0C0E100000000000000000A1;
			remoteInfo = Polleneus;
		};
/* End PBXContainerItemProxy section */

/* Begin PBXFileReference section */
		0C0E100000000000000000D1 /* Polleneus.app */ = {isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = Polleneus.app; sourceTree = BUILT_PRODUCTS_DIR; };
		0C0E100000000000000000D2 /* PolleneusTests.xctest */ = {isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = PolleneusTests.xctest; sourceTree = BUILT_PRODUCTS_DIR; };
/* End PBXFileReference section */

/* Begin PBXFileSystemSynchronizedRootGroup section */
		0C0E100000000000000000F1 /* Polleneus */ = {
			isa = PBXFileSystemSynchronizedRootGroup;
			path = Polleneus;
			sourceTree = "<group>";
		};
		0C0E100000000000000000F2 /* PolleneusTests */ = {
			isa = PBXFileSystemSynchronizedRootGroup;
			path = PolleneusTests;
			sourceTree = "<group>";
		};
/* End PBXFileSystemSynchronizedRootGroup section */

/* Begin PBXFrameworksBuildPhase section */
		0C0E100000000000000000C1 /* Frameworks */ = {
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		};
		0C0E100000000000000000C2 /* Frameworks */ = {
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
		0C0E100000000000000000E1 = {
			isa = PBXGroup;
			children = (
				0C0E100000000000000000F1 /* Polleneus */,
				0C0E100000000000000000F2 /* PolleneusTests */,
				0C0E100000000000000000E2 /* Products */,
			);
			sourceTree = "<group>";
		};
		0C0E100000000000000000E2 /* Products */ = {
			isa = PBXGroup;
			children = (
				0C0E100000000000000000D1 /* Polleneus.app */,
				0C0E100000000000000000D2 /* PolleneusTests.xctest */,
			);
			name = Products;
			sourceTree = "<group>";
		};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
		0C0E100000000000000000A1 /* Polleneus */ = {
			isa = PBXNativeTarget;
			buildConfigurationList = 0C0E1000000000000000009A /* Build configuration list for PBXNativeTarget "Polleneus" */;
			buildPhases = (
				0C0E100000000000000000B5 /* Sources */,
				0C0E100000000000000000C1 /* Frameworks */,
				0C0E100000000000000000B6 /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
			);
			fileSystemSynchronizedGroups = (
				0C0E100000000000000000F1 /* Polleneus */,
			);
			name = Polleneus;
			packageProductDependencies = (
			);
			productName = Polleneus;
			productReference = 0C0E100000000000000000D1 /* Polleneus.app */;
			productType = "com.apple.product-type.application";
		};
		0C0E100000000000000000A2 /* PolleneusTests */ = {
			isa = PBXNativeTarget;
			buildConfigurationList = 0C0E1000000000000000009B /* Build configuration list for PBXNativeTarget "PolleneusTests" */;
			buildPhases = (
				0C0E100000000000000000B7 /* Sources */,
				0C0E100000000000000000C2 /* Frameworks */,
				0C0E100000000000000000B8 /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
				0C0E100000000000000000B2 /* PBXTargetDependency */,
			);
			fileSystemSynchronizedGroups = (
				0C0E100000000000000000F2 /* PolleneusTests */,
			);
			name = PolleneusTests;
			packageProductDependencies = (
			);
			productName = PolleneusTests;
			productReference = 0C0E100000000000000000D2 /* PolleneusTests.xctest */;
			productType = "com.apple.product-type.bundle.unit-test";
		};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
		0C0E1000000000000000000A /* Project object */ = {
			isa = PBXProject;
			attributes = {
				BuildIndependentTargetsInParallel = 1;
				LastUpgradeCheck = 2620;
				TargetAttributes = {
					0C0E100000000000000000A1 = {
						CreatedOnToolsVersion = 26.2;
					};
					0C0E100000000000000000A2 = {
						CreatedOnToolsVersion = 26.2;
						TestTargetID = 0C0E100000000000000000A1;
					};
				};
			};
			buildConfigurationList = 0C0E10000000000000000099 /* Build configuration list for PBXProject "Polleneus" */;
			compatibilityVersion = "Xcode 15.0";
			developmentRegion = en;
			hasScannedForEncodings = 0;
			knownRegions = (
				en,
				Base,
			);
			mainGroup = 0C0E100000000000000000E1;
			minimizedProjectReferenceProxies = 1;
			preferredProjectObjectVersion = 77;
			productRefGroup = 0C0E100000000000000000E2 /* Products */;
			projectDirPath = "";
			projectRoot = "";
			targets = (
				0C0E100000000000000000A1 /* Polleneus */,
				0C0E100000000000000000A2 /* PolleneusTests */,
			);
		};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
		0C0E100000000000000000B6 /* Resources */ = {
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		};
		0C0E100000000000000000B8 /* Resources */ = {
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
		0C0E100000000000000000B5 /* Sources */ = {
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		};
		0C0E100000000000000000B7 /* Sources */ = {
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		};
/* End PBXSourcesBuildPhase section */

/* Begin PBXTargetDependency section */
		0C0E100000000000000000B2 /* PBXTargetDependency */ = {
			isa = PBXTargetDependency;
			target = 0C0E100000000000000000A1 /* Polleneus */;
			targetProxy = 0C0E100000000000000000B1 /* PBXContainerItemProxy */;
		};
/* End PBXTargetDependency section */

/* Begin XCBuildConfiguration section */
		0C0E10000000000000000091 /* Debug */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ANALYZER_NONNULL = YES;
				CLANG_ANALYZER_NUMBER_OBJECT_CONVERSION = YES_AGGRESSIVE;
				CLANG_CXX_LANGUAGE_STANDARD = "gnu++20";
				CLANG_ENABLE_MODULES = YES;
				CLANG_ENABLE_OBJC_ARC = YES;
				CLANG_ENABLE_OBJC_WEAK = YES;
				CLANG_WARN_BLOCK_CAPTURE_AUTORELEASING = YES;
				CLANG_WARN_BOOL_CONVERSION = YES;
				CLANG_WARN_COMMA = YES;
				CLANG_WARN_CONSTANT_CONVERSION = YES;
				CLANG_WARN_DEPRECATED_OBJC_IMPLEMENTATIONS = YES;
				CLANG_WARN_DIRECT_OBJC_ISA_USAGE = YES_ERROR;
				CLANG_WARN_DOCUMENTATION_COMMENTS = YES;
				CLANG_WARN_EMPTY_BODY = YES;
				CLANG_WARN_ENUM_CONVERSION = YES;
				CLANG_WARN_INFINITE_RECURSION = YES;
				CLANG_WARN_INT_CONVERSION = YES;
				CLANG_WARN_NON_LITERAL_NULL_CONVERSION = YES;
				CLANG_WARN_OBJC_IMPLICIT_RETAIN_SELF = YES;
				CLANG_WARN_OBJC_LITERAL_CONVERSION = YES;
				CLANG_WARN_OBJC_ROOT_CLASS = YES_ERROR;
				CLANG_WARN_QUOTED_INCLUDE_IN_FRAMEWORK_HEADER = YES;
				CLANG_WARN_RANGE_LOOP_ANALYSIS = YES;
				CLANG_WARN_STRICT_PROTOTYPES = YES;
				CLANG_WARN_SUSPICIOUS_MOVE = YES;
				CLANG_WARN_UNGUARDED_AVAILABILITY = YES_AGGRESSIVE;
				CLANG_WARN_UNREACHABLE_CODE = YES;
				CLANG_WARN__DUPLICATE_METHOD_MATCH = YES;
				COPY_PHASE_STRIP = NO;
				DEBUG_INFORMATION_FORMAT = dwarf;
				ENABLE_STRICT_OBJC_MSGSEND = YES;
				ENABLE_TESTABILITY = YES;
				ENABLE_USER_SCRIPT_SANDBOXING = YES;
				GCC_C_LANGUAGE_STANDARD = gnu17;
				GCC_DYNAMIC_NO_PIC = NO;
				GCC_NO_COMMON_BLOCKS = YES;
				GCC_OPTIMIZATION_LEVEL = 0;
				GCC_PREPROCESSOR_DEFINITIONS = (
					"DEBUG=1",
					"$(inherited)",
				);
				GCC_WARN_64_TO_32_BIT_CONVERSION = YES;
				GCC_WARN_ABOUT_RETURN_TYPE = YES_ERROR;
				GCC_WARN_UNDECLARED_SELECTOR = YES;
				GCC_WARN_UNINITIALIZED_AUTOS = YES_AGGRESSIVE;
				GCC_WARN_UNUSED_FUNCTION = YES;
				GCC_WARN_UNUSED_VARIABLE = YES;
				IPHONEOS_DEPLOYMENT_TARGET = 26.0;
				LOCALIZATION_PREFERS_STRING_CATALOGS = YES;
				MTL_ENABLE_DEBUG_INFO = INCLUDE_SOURCE;
				MTL_FAST_MATH = YES;
				ONLY_ACTIVE_ARCH = YES;
				SDKROOT = iphoneos;
				SWIFT_ACTIVE_COMPILATION_CONDITIONS = "DEBUG $(inherited)";
				SWIFT_OPTIMIZATION_LEVEL = "-Onone";
				SWIFT_VERSION = 6.0;
			};
			name = Debug;
		};
		0C0E10000000000000000092 /* Release */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ANALYZER_NONNULL = YES;
				CLANG_ANALYZER_NUMBER_OBJECT_CONVERSION = YES_AGGRESSIVE;
				CLANG_CXX_LANGUAGE_STANDARD = "gnu++20";
				CLANG_ENABLE_MODULES = YES;
				CLANG_ENABLE_OBJC_ARC = YES;
				CLANG_ENABLE_OBJC_WEAK = YES;
				CLANG_WARN_BLOCK_CAPTURE_AUTORELEASING = YES;
				CLANG_WARN_BOOL_CONVERSION = YES;
				CLANG_WARN_COMMA = YES;
				CLANG_WARN_CONSTANT_CONVERSION = YES;
				CLANG_WARN_DEPRECATED_OBJC_IMPLEMENTATIONS = YES;
				CLANG_WARN_DIRECT_OBJC_ISA_USAGE = YES_ERROR;
				CLANG_WARN_DOCUMENTATION_COMMENTS = YES;
				CLANG_WARN_EMPTY_BODY = YES;
				CLANG_WARN_ENUM_CONVERSION = YES;
				CLANG_WARN_INFINITE_RECURSION = YES;
				CLANG_WARN_INT_CONVERSION = YES;
				CLANG_WARN_NON_LITERAL_NULL_CONVERSION = YES;
				CLANG_WARN_OBJC_IMPLICIT_RETAIN_SELF = YES;
				CLANG_WARN_OBJC_LITERAL_CONVERSION = YES;
				CLANG_WARN_OBJC_ROOT_CLASS = YES_ERROR;
				CLANG_WARN_QUOTED_INCLUDE_IN_FRAMEWORK_HEADER = YES;
				CLANG_WARN_RANGE_LOOP_ANALYSIS = YES;
				CLANG_WARN_STRICT_PROTOTYPES = YES;
				CLANG_WARN_SUSPICIOUS_MOVE = YES;
				CLANG_WARN_UNGUARDED_AVAILABILITY = YES_AGGRESSIVE;
				CLANG_WARN_UNREACHABLE_CODE = YES;
				CLANG_WARN__DUPLICATE_METHOD_MATCH = YES;
				COPY_PHASE_STRIP = NO;
				DEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
				ENABLE_NS_ASSERTIONS = NO;
				ENABLE_STRICT_OBJC_MSGSEND = YES;
				ENABLE_USER_SCRIPT_SANDBOXING = YES;
				GCC_C_LANGUAGE_STANDARD = gnu17;
				GCC_NO_COMMON_BLOCKS = YES;
				GCC_WARN_64_TO_32_BIT_CONVERSION = YES;
				GCC_WARN_ABOUT_RETURN_TYPE = YES_ERROR;
				GCC_WARN_UNDECLARED_SELECTOR = YES;
				GCC_WARN_UNINITIALIZED_AUTOS = YES_AGGRESSIVE;
				GCC_WARN_UNUSED_FUNCTION = YES;
				GCC_WARN_UNUSED_VARIABLE = YES;
				IPHONEOS_DEPLOYMENT_TARGET = 26.0;
				LOCALIZATION_PREFERS_STRING_CATALOGS = YES;
				MTL_ENABLE_DEBUG_INFO = NO;
				MTL_FAST_MATH = YES;
				SDKROOT = iphoneos;
				SWIFT_COMPILATION_MODE = wholemodule;
				SWIFT_VERSION = 6.0;
				VALIDATE_PRODUCT = YES;
			};
			name = Release;
		};
		0C0E10000000000000000093 /* Debug */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				ENABLE_PREVIEWS = YES;
				GENERATE_INFOPLIST_FILE = YES;
				INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES;
				INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents = YES;
				INFOPLIST_KEY_UILaunchScreen_Generation = YES;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
				);
				MARKETING_VERSION = 0.1.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.polleneus.client;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_EMIT_LOC_STRINGS = YES;
				TARGETED_DEVICE_FAMILY = 1;
			};
			name = Debug;
		};
		0C0E10000000000000000094 /* Release */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				ENABLE_PREVIEWS = YES;
				GENERATE_INFOPLIST_FILE = YES;
				INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES;
				INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents = YES;
				INFOPLIST_KEY_UILaunchScreen_Generation = YES;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
				);
				MARKETING_VERSION = 0.1.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.polleneus.client;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_EMIT_LOC_STRINGS = YES;
				TARGETED_DEVICE_FAMILY = 1;
			};
			name = Release;
		};
		0C0E10000000000000000095 /* Debug */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				BUNDLE_LOADER = "$(TEST_HOST)";
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				GENERATE_INFOPLIST_FILE = YES;
				MARKETING_VERSION = 0.1.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.polleneus.client.tests;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_EMIT_LOC_STRINGS = NO;
				TARGETED_DEVICE_FAMILY = 1;
				TEST_HOST = "$(BUILT_PRODUCTS_DIR)/Polleneus.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/Polleneus";
			};
			name = Debug;
		};
		0C0E10000000000000000096 /* Release */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				BUNDLE_LOADER = "$(TEST_HOST)";
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				GENERATE_INFOPLIST_FILE = YES;
				MARKETING_VERSION = 0.1.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.polleneus.client.tests;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_EMIT_LOC_STRINGS = NO;
				TARGETED_DEVICE_FAMILY = 1;
				TEST_HOST = "$(BUILT_PRODUCTS_DIR)/Polleneus.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/Polleneus";
			};
			name = Release;
		};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
		0C0E10000000000000000099 /* Build configuration list for PBXProject "Polleneus" */ = {
			isa = XCConfigurationList;
			buildConfigurations = (
				0C0E10000000000000000091 /* Debug */,
				0C0E10000000000000000092 /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		};
		0C0E1000000000000000009A /* Build configuration list for PBXNativeTarget "Polleneus" */ = {
			isa = XCConfigurationList;
			buildConfigurations = (
				0C0E10000000000000000093 /* Debug */,
				0C0E10000000000000000094 /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		};
		0C0E1000000000000000009B /* Build configuration list for PBXNativeTarget "PolleneusTests" */ = {
			isa = XCConfigurationList;
			buildConfigurations = (
				0C0E10000000000000000095 /* Debug */,
				0C0E10000000000000000096 /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		};
/* End XCConfigurationList section */
	};
	rootObject = 0C0E1000000000000000000A /* Project object */;
}
```

- [x] **Step 4: Write the shared scheme `client-ios/Polleneus.xcodeproj/xcshareddata/xcschemes/Polleneus.xcscheme`**

(Shared explicitly — schemes are user-local by default and would land in git-ignored xcuserdata; the
I1 DoD requires the CI scheme shared.)

```xml
<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "2620"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "0C0E100000000000000000A1"
               BuildableName = "Polleneus.app"
               BlueprintName = "Polleneus"
               ReferencedContainer = "container:Polleneus.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES"
      shouldAutocreateTestPlan = "YES">
      <Testables>
         <TestableReference
            skipped = "NO">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "0C0E100000000000000000A2"
               BuildableName = "PolleneusTests.xctest"
               BlueprintName = "PolleneusTests"
               ReferencedContainer = "container:Polleneus.xcodeproj">
            </BuildableReference>
         </TestableReference>
      </Testables>
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "0C0E100000000000000000A1"
            BuildableName = "Polleneus.app"
            BlueprintName = "Polleneus"
            ReferencedContainer = "container:Polleneus.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "0C0E100000000000000000A1"
            BuildableName = "Polleneus.app"
            BlueprintName = "Polleneus"
            ReferencedContainer = "container:Polleneus.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
```

- [x] **Step 5: Verify the project parses and lists both targets**

Run (from `client-ios/`): `xcodebuild -list -project Polleneus.xcodeproj`
Expected: Targets `Polleneus`, `PolleneusTests`; scheme `Polleneus`.

- [x] **Step 6: Build for the Simulator (unsigned)**

Run (from `client-ios/`):
```bash
xcodebuild build -project Polleneus.xcodeproj -scheme Polleneus \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' CODE_SIGNING_ALLOWED=NO
```
Expected: `** BUILD SUCCEEDED **`

- [x] **Step 7: Hygiene gate still passes (pbxproj is the likeliest leak vector)**

Run: `sh client-ios/scripts/identity-hygiene.sh; echo "exit=$?"`
Expected: `exit=0`

- [x] **Step 8: Commit**

```bash
git add client-ios/Polleneus.xcodeproj client-ios/Polleneus
git commit -m "client-ios: I1a — Xcode project skeleton (app + test targets, shared scheme, iOS 26 floor, no signing)"
```

---

### Task 3: Test target proves itself (scaffold sanity test)

**Files:**
- Create: `client-ios/PolleneusTests/ScaffoldTests.swift`

- [x] **Step 1: Write the test**

```swift
import Foundation
import Testing
@testable import Polleneus

struct ScaffoldTests {
    /// The scaffold's one load-bearing identity fact (kickoff ID6): the app builds as
    /// com.polleneus.client — the Android appId mirror — and the shell view constructs.
    @MainActor
    @Test func appShellConstructsUnderTheRightIdentity() {
        _ = ContentView()
        #expect(Bundle.main.bundleIdentifier == "com.polleneus.client")
    }
}
```

- [x] **Step 2: Run the suite — expect PASS**

Run (from `client-ios/`):
```bash
xcodebuild test -project Polleneus.xcodeproj -scheme Polleneus \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' CODE_SIGNING_ALLOWED=NO
```
Expected: `** TEST SUCCEEDED **`, 1 test passed.

- [x] **Step 3: Commit**

```bash
git add client-ios/PolleneusTests/ScaffoldTests.swift
git commit -m "client-ios: I1a — test target online (scaffold sanity test on the Simulator)"
```

---

### Task 4: The copy-law gate (Swift mirror of Android's CopyLawTest)

**Files:**
- Create: `client-ios/PolleneusTests/CopyLawTests.swift`

Mirrors `client/app/src/test/java/com/polleneus/client/CopyLawTest.kt`: same banned regexes, same
per-file+exact-phrase allowlist mechanism, same north-star single-source rule. Scans only the app
source tree (`client-ios/Polleneus/`), never the tests (same as Android scanning only `src/main`).
IQ6 rule-until-answered applies: no allowlist entries at I1a ("hardware-backed" wording, no "Secure
Enclave" string exists yet); §7-addendum entries land at I2 with their screens.

North-star delta (documented, deliberate): Android requires the canonical sentence in exactly
`OnboardingFlow.kt`. No onboarding exists until I2, so the I1 form passes on zero occurrences and
pins the only permitted location; I2 tightens it to exactly-once when the screen lands.

- [x] **Step 1: Write the test**

```swift
import Foundation
import Testing

/// The copy-law gate (I1 DoD) — Swift mirror of the Android `CopyLawTest`: design-system §6's
/// banned list, enforced over every string literal in the app source tree (UI copy, log lines —
/// copy is copy). The two gates must not drift: changing either banned list is a copy-review
/// decision made on both, never a local convenience.
///
/// A hit is either a defect or a deliberate honest NEGATION ("There is no invisible mode."),
/// which must be allowlisted here explicitly, with the burden on the reviewer. This test is a
/// floor, not the audit: the human §5/§6 pass still runs on every PR.
struct CopyLawTests {

    /// Banned everywhere (brief §3, design system §6). Case-insensitive.
    /// (Patterns stored as strings — `Regex` is not Sendable, so under Swift 6 strict
    /// concurrency the compiled forms are built per test run, not shared statically.)
    private static let bannedPatterns: [String] = [
        #"\banonymous\b"#,
        #"\banonymously\b"#,
        #"\banonymity\b"#,
        #"\buntraceable\b"#,
        #"\bundetectable\b"#,
        #"\binvisible\b"#,
        #"can'?not? be tracked"#,
        #"military[- ]grade"#,
        #"\bunbreakable\b"#,
        #"nsa[- ]proof"#,
        #"\bsecure\b"#,       // unqualified "secure" is a claim; IQ6: say "hardware-backed"
        #"\bguaranteed?\b"#,
        #"\bdelivered\b"#,
        #"\bdelivery\b"#,     // only honest negations may pass
        #"\bonline\b"#,       // presence doesn't exist here
        #"\boffline\b"#,
        #"forward[- ]secre"#, // FS is DEFERRED; no implication
    ]

    private static func bannedRegexes() -> [Regex<AnyRegexOutput>] {
        bannedPatterns.map { try! Regex($0).ignoresCase() }
    }

    /// Honest negations / required disclosures, allowed by exact phrase AND file — an
    /// exemption never leaks past the screen that earned it. Adding here is a copy-review
    /// decision, not a convenience. Empty at I1a by design (IQ6): the §7-addendum negations
    /// arrive at I2 with the screens that earn them.
    private static let allowedPhrases: [(file: String, phrase: String)] = []

    @Test func clientCopyContainsNoBannedClaims() throws {
        let root = Self.sourceRoot()
        try #require(FileManager.default.fileExists(atPath: root.path),
                     "app source root not found — the gate must fail loudly, never skip silently")

        let banned = Self.bannedRegexes()
        var violations: [String] = []
        for file in try Self.swiftFiles(under: root) {
            let allowedHere = Self.allowedPhrases.filter { $0.file == file.lastPathComponent }.map(\.phrase)
            let lines = try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n")
            for (i, line) in lines.enumerated() {
                for literal in Self.stringLiterals(in: line) {
                    let cleaned = allowedHere.reduce(literal) { $0.replacingOccurrences(of: $1, with: "") }
                    for rx in banned {
                        if let m = cleaned.firstMatch(of: rx) {
                            violations.append("\(file.lastPathComponent):\(i + 1) banned \"\(cleaned[m.range])\" in: \(literal)")
                        }
                    }
                }
            }
        }
        #expect(violations.isEmpty,
                "Copy-law violations (design system §6). Fix the copy or — for an honest negation only — allowlist the exact phrase:\n\(violations.joined(separator: "\n"))")
    }

    @Test func northStarWordingIsSingleSourced() throws {
        // "Quote it, not paraphrase it" (design system §5): the canonical sentence may live in
        // exactly one place. I1 form: zero occurrences pass (no onboarding exists yet) but the
        // only permitted location is pinned; I2 tightens this to require exactly-once, mirroring
        // Android's gate, when OnboardingFlow.swift lands.
        let root = Self.sourceRoot()
        try #require(FileManager.default.fileExists(atPath: root.path))
        let hits = try Self.swiftFiles(under: root)
            .filter { try String(contentsOf: $0, encoding: .utf8)
                .contains("What you say, and who you say it to, are hidden.") }
            .map(\.lastPathComponent)
        #expect(hits.isEmpty || hits == ["OnboardingFlow.swift"],
                "the canonical north-star sentence must live in OnboardingFlow.swift and nowhere else (found: \(hits))")
    }

    // MARK: - mechanics (mirrors the Kotlin gate's line-based scan, limitations and all)

    /// String literals on one line; ignores line/doc/block-comment lines (comments may quote
    /// banned words while explaining why they're banned). Deliberate parity with the Kotlin
    /// scanner: multi-line and raw literals are not parsed, and text after "//" is dropped even
    /// inside a literal — app copy therefore lives in plain one-line literals; a style change
    /// here is a gate change on BOTH platforms, reviewed together.
    private static func stringLiterals(in line: String) -> [String] {
        let t = line.drop(while: { $0 == " " || $0 == "\t" })
        if t.hasPrefix("//") || t.hasPrefix("*") || t.hasPrefix("/*") { return [] }
        let code = line.components(separatedBy: "//").first ?? line
        let rx = #/"((?:[^"\\]|\\.)*)"/#
        return code.matches(of: rx).map { String($0.1) }
    }

    private static func swiftFiles(under root: URL) throws -> [URL] {
        guard let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else {
            return []
        }
        return e.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }

    /// …/client-ios/PolleneusTests/CopyLawTests.swift → …/client-ios/Polleneus
    /// (#filePath is compile-time: on CI this is the checkout path, readable from the
    /// Simulator-hosted test process — same pattern as fixture-loading tests.)
    private static func sourceRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // PolleneusTests/
            .deletingLastPathComponent()   // client-ios/
            .appendingPathComponent("Polleneus")
    }
}
```

- [x] **Step 2: Run the suite — expect PASS on the clean scaffold**

Run (from `client-ios/`):
```bash
xcodebuild test -project Polleneus.xcodeproj -scheme Polleneus \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' CODE_SIGNING_ALLOWED=NO
```
Expected: `** TEST SUCCEEDED **`, 3 tests passed.

- [x] **Step 3: Prove the gate BITES — inject a banned claim, expect FAIL**

Append to `client-ios/Polleneus/ContentView.swift` (temporarily):
```swift
// GATE BITE TEST — must never be committed
private let bite = Text("your messages are delivered anonymously")
```
Re-run the Step 2 command.
Expected: `** TEST FAILED **`; the failure message names `ContentView.swift`, the line, and both
banned words ("delivered", "anonymously").

- [x] **Step 4: Revert the injection, re-run — expect PASS**

Remove the two injected lines; re-run Step 2's command.
Expected: `** TEST SUCCEEDED **`.
Then confirm the working tree is clean of the bite: `git diff --stat` shows only intended files.

- [x] **Step 5: Commit**

```bash
git add client-ios/PolleneusTests/CopyLawTests.swift
git commit -m "client-ios: I1a — copy-law gate (Swift mirror of CopyLawTest; bite-verified)"
```

---

### Task 5: CI job — build + unit tests + both gates on every push

**Files:**
- Modify: `.github/workflows/ci.yml` (append a `client-ios` job after the `client` job)

- [x] **Step 1: Append the job to `.github/workflows/ci.yml`**

```yaml
  client-ios:
    name: client-ios (build + unit + copy-law + identity-hygiene)
    runs-on: macos-26
    timeout-minutes: 30          # cold Simulator boot dominates; no caches assumed
    defaults:
      run:
        working-directory: client-ios
    steps:
      - uses: actions/checkout@34e114876b0b11c390a56381ad16ebd13914f8d5 # v4 (SHA-pinned, supply-chain)
      # Xcode pin (I1 DoD / ID6): recorded HERE, matches the dev machine (26.2 / 17C52). If the
      # runner image drops this version the job fails loudly and the pin is bumped deliberately —
      # never silently floated to "latest".
      - name: Pin Xcode 26.2
        run: sudo xcode-select -s /Applications/Xcode_26.2.app && xcodebuild -version
      - name: Identity-hygiene gate (ID6)
        run: sh scripts/identity-hygiene.sh
      # Debug + Simulator ONLY; CODE_SIGNING_ALLOWED=NO — no signing identity exists in CI, by
      # design (cold-account rule; nothing installable ships before B1). The unit suite includes
      # the copy-law gate (CopyLawTests).
      - name: Build + unit tests (Simulator, unsigned)
        run: |
          DEVICE=$(xcrun simctl list devices available | sed -n 's/^ *\(iPhone [^(]*\)(.*/\1/p' | head -n 1 | sed 's/ *$//')
          echo "using simulator: $DEVICE"
          xcodebuild test -project Polleneus.xcodeproj -scheme Polleneus \
            -destination "platform=iOS Simulator,name=$DEVICE" \
            CODE_SIGNING_ALLOWED=NO
```

- [x] **Step 2: Validate the workflow parses**

Run: `python3 -c "import yaml,sys; yaml.safe_load(open('.github/workflows/ci.yml')); print('yaml ok')"`
Expected: `yaml ok`

- [x] **Step 3: Dry-run the CI steps locally, verbatim**

From `client-ios/`: run the hygiene gate, then the DEVICE-selection + xcodebuild lines exactly as
written in the job (the sed must resolve to a real local simulator, e.g. `iPhone 17 Pro`).
Expected: gate exit 0; `** TEST SUCCEEDED **`.

- [x] **Step 4: Commit**

```bash
git add .github/workflows/ci.yml
git commit -m "ci: client-ios job — build + unit + copy-law + identity-hygiene on macos-26, Xcode 26.2 pinned"
```

---

### Task 6: Adversarial review → PR → CI green

- [x] **Step 1: In-loop adversarial review (project law: runs before every PR)**

Dispatch a reviewer over `git diff main...HEAD` with three lenses: (a) kickoff-spec fidelity (ID2,
ID5/IQ1, ID6, I1 DoD rows), (b) identity hygiene beyond the grep (anything machine-specific in any
file, incl. this plan), (c) honesty — no overclaiming in comments/PR text (gates are floors, not
audits). Fix findings; re-run both gates + the test suite after any fix.

- [x] **Step 2: Add this plan document**

```bash
git add docs/superpowers/plans/2026-07-03-client-ios-i1a-scaffold.md
git commit -m "docs: I1a implementation plan (client-ios scaffold, CI, hygiene)"
```

- [ ] **Step 3: Push and open the PR (always --base main; identity via the wrapper)**

```bash
git push -u origin client-ios/i1a-scaffold
# then open the PR via the project's GitHub identity wrapper (see the local runbook — its
# mechanics are never described in this repo): --base main, title prefixed "client-ios:",
# body stating what's in, what's deferred to I1b, DoD rows covered, gates bite-verified; iOS track.
```

- [ ] **Step 4: Watch CI to green; iterate if the macos-26 image disagrees**

Watch checks via the identity wrapper (`pr checks <PR#> --watch`).
Expected: all jobs green, including the new `client-ios` job. Known first-run risks (fix forward,
one commit per fix): exact Xcode app path on the runner image; available simulator device names.
Merging is a HUMAN gate — request it in the PR; do not self-merge.

---

## Deferred to I1b (tracked, not forgotten)

Tokens file (design-system §3, incl. the IQ9 fixed-vs-scaled decision) · Martian Mono + Archivo
bundled + OFL texts in-app · `MeshController` Swift contract + `MockMeshController` (7 scripted
scenarios, fan-out `AsyncStream` law) · Home vs design-system §5 with side-by-side Simulator
screenshot review (human) · north-star test tightened at I2.

---

## Execution notes (2026-07-03 — deltas from the plan as written)

Executed same-day, inline. Where the shipped files differ from the snippets above, the shipped
files are authoritative; deltas and why:

- **Adversarial review (Task 6.1) ran with two parallel reviewers and returned FIX-FIRST;**
  all branch findings were fixed before the PR:
  - *(blocker)* this plan's Task 6 originally quoted the GitHub-identity wrapper path — redacted
    before the doc was ever committed.
  - `identity-hygiene.sh` was substantially hardened beyond the Task 1 snippet: fail-closed on git
    errors (rc>1 handling + worktree preflight), no self-exclusion (pattern literals spelled split
    so the script scans itself), team-id plist/entitlement spellings added, runtime-derived
    username/full-name checks (skipped for CI identities), and an inverted encoding sweep (only
    us-ascii/utf-8 pass — BOM-less UTF-16 classifies as "binary", so allowlisting encodings is the
    only fail-closed shape). Every previously demonstrated evasion re-tested: all caught.
  - `CopyLawTests.swift` gained `.wordBoundaryKind(.simple)` (Swift's default \b is Unicode
    UAX #29 — weaker than Kotlin's on strings like "state:online"; parity restored) and non-empty
    scan-set requirements (vacuous-pass hole closed).
  - `ci.yml`: empty-DEVICE guard + explicit `Xcode 26.2` version assertion after xcode-select.
  - `project.pbxproj`: contradictory `compatibilityVersion = "Xcode 15.0"` removed.
  - The I0 spec's stale "DRAFT — awaiting sign-off" status line was corrected (signed off via
    PR #69) and ID6 gained a coverage-honesty parenthetical (username literals are runtime-derived
    locally, not CI-matchable; raw un-keyed Team IDs are a recorded limit).
- Build gotchas hit during execution: `import Testing` does not re-export Foundation (ScaffoldTests
  needed `import Foundation`); Swift 6 strict concurrency forbids `static let` of non-Sendable
  `Regex` (patterns stored as strings, compiled per run); one local Simulator wedge
  ("failed preflight checks / Busy") cured by `simctl erase` — two consecutive green runs after.
- Known shared-floor items carried forward (parity with Android, documented): multi-line/concat/
  interpolation literal evasions; "seen/read (as receipts)" absent from both banned lists; pbxproj
  `INFOPLIST_KEY_*UsageDescription` strings enter the copy gate at I4 per IQ6.
