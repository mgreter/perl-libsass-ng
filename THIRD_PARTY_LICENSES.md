# Third-party licenses and local changes

The project's own code is covered by [LICENSE](LICENSE). The checkout also
contains the third-party code below, including code not enabled in the default
build. Its original licenses and notices continue to apply; the project's MIT
license does not replace them. The descriptions of changes are summaries, not
exhaustive diffs.

This is an inventory, not legal advice or a substitute for the license texts.
For a source or binary release, include the notices and license texts required
by the components actually distributed, and review the open provenance issues
below. In particular, binary packages cannot rely on source files that are not
included in the package to supply required notices.

## LibSass

LibSass itself has its own [MIT license](libsass/LICENSE).

| Component | Location and license | Local changes / notes |
| --- | --- | --- |
| [string-view-lite](https://github.com/nonstd-lite/string-view-lite/tree/v1.8.2) 1.8.2 | [string_view.hpp](libsass/src/nonstd/string_view.hpp), [BSL-1.0](libsass/src/nonstd/LICENSE.txt) | Unmodified upstream header. The separate LibSass shim selects its nonstd implementation consistently in C++11 and newer modes. |
| [fast_float](https://github.com/fastfloat/fast_float/tree/v6.1.6) 6.1.6 | [src/fast_float](libsass/src/fast_float/); [MIT](libsass/src/fast_float/LICENSE-MIT), [Apache-2.0](libsass/src/fast_float/LICENSE-APACHE), or [BSL-1.0](libsass/src/fast_float/LICENSE-BOOST) | Unmodified upstream headers; all three alternative license texts are retained. Supplies integer and floating-point `from_chars`, not `to_chars`. Used internally without changing the C++11 baseline or public C API. |
| [cpp-btree](https://code.google.com/archive/p/cpp-btree/) | [src/abseil](libsass/src/abseil/), [Apache-2.0](libsass/src/abseil/LICENSE.txt) | This is cpp-btree, not the modern Abseil library. Imported from the [JGRennison fork](https://github.com/JGRennison/cpp-btree/tree/79778ad53deb80a8cd1fb3b2bba3814739bfac33); the [README](libsass/src/abseil/README.txt) describes its changes, including move support, unsigned sizes, iterators, allocator updates and C++20 fixes. Notices identifying the modified fork were added to its seven headers. |
| [sfl-library](https://github.com/slavenf/sfl-library) 2.2.0 | [src/sfl](libsass/src/sfl/), [zlib license](libsass/src/sfl/LICENSE.txt) | LibSass uses the redesigned small unordered linear map and retains an older-GCC exception-attribute workaround. Altered source versions must be plainly marked. |
| [Tessil containers](https://github.com/Tessil) | [src/tessil](libsass/src/tessil/), [MIT](libsass/src/tessil/LICENSE) and header notices | Includes ordered-map, hopscotch-map, robin-map, array-hash and sparse-map. Robin-map 1.4.1 retains C++11 adaptations; hopscotch-map has local compatibility and feature changes. |
| [utfcpp](https://github.com/nemtrif/utfcpp) 5.0.0 | [src/utf8](libsass/src/utf8/); permissive license in [core.h](libsass/src/utf8/core.h) | LibSass adapts its Unicode types and decoder call sites. Preserve the header notices in source distributions. |
| [unordered_dense](https://github.com/martinus/unordered_dense) 5.3.3 | [unordered_dense.h](libsass/src/ankerl/unordered_dense.h), [stl.h](libsass/src/ankerl/stl.h); MIT notices in the headers | Vendored for optional use; not part of the normal C++11 build. |
| [rapidhash](https://github.com/Nicoshev/rapidhash) | [rapidhash.h](libsass/src/ankerl/rapidhash.h); MIT notice in the header | Includes attribution to wyhash. |
| [fast-vector](https://github.com/sigerror/fast-vector) | [fast_vector.h](libsass/src/ankerl/fast_vector.h); MIT notice in the header | The upstream copyright and license notice was restored locally. The include is currently disabled. |
| [CRC++](https://github.com/d-bahr/CRCpp) 1.2.3.0 | [src/md5.hpp](libsass/src/md5.hpp); BSD-3-Clause notice in the header | Despite the filename this is CRC++, not MD5. LibSass retains local formatting and compatibility changes; currently used by a focused test. |
| [CCAN JSON](https://github.com/rustyrussell/ccan/tree/master/ccan/json) | [json.cpp](libsass/src/json.cpp), [json.hpp](libsass/src/json.hpp), [c99func.c](libsass/src/c99func.c); MIT notices in the files | Adapted for C++, MSVC, UTF-8 handling and exception-safe allocation and tree cleanup. |
| [libb64](https://sourceforge.net/projects/libb64/) | [cencode.cpp](libsass/src/cencode.cpp), [src/b64](libsass/src/b64/); public-domain dedication in the files | C++ namespace and state initialization; line wrapping is disabled for source-map data URLs. The unused line counter no longer increments. |
| MurmurHash2 and MurmurHash3 | [MurmurHash2.hpp](libsass/src/MurmurHash2.hpp), [MurmurHash3.hpp](libsass/src/MurmurHash3.hpp); public-domain notices in the headers | Adapted as header-only 32-bit implementations. |
| [tl::optional](https://github.com/TartanLlama/optional) 1.1.0 | [optional.hpp](libsass/src/shim/optional.hpp); [CC0-1.0](https://creativecommons.org/publicdomain/zero/1.0/) dedication in the header | Bundled C++ optional implementation. |
| [ThreadLocal](https://github.com/wang-bin/ThreadLocal) | [thread_local.hpp](libsass/src/thread_local.hpp), [MPL-2.0](libsass/src/MPL-2.0.txt); detection code also appears in [memory_config.hpp](libsass/src/memory_config.hpp) | Adapted for LibSass, including disabling debug output by default. MPL-covered source and modifications remain under MPL-2.0. When distributing executable forms containing it, make the corresponding covered source available and tell recipients how to obtain it. |

LibSass also includes the [Autoconf C++11 macro](libsass/m4/m4-ax_cxx_compile_stdcxx_11.m4),
whose own permissive notice must be preserved, and the Automake
[TAP driver](libsass/script/tap-driver), licensed GPL-2.0-or-later with the
specific exception stated in that file. Check the exception's conditions for
each distribution.

## Plugins and Perl support

The plugin repositories have their own MIT licenses:
[digest](plugins/digest/LICENSE), [glob](plugins/glob/LICENSE),
[image-size](plugins/img-size/LICENSE), [math](plugins/math/LICENSE),
[tests](plugins/tests/LICENSE), and [SassC](plugins/sassc/LICENSE).
Their embedded material has additional terms:

| Component | Location and license | Local changes / notes |
| --- | --- | --- |
| libb64 | [digest/vendor/b64](plugins/digest/vendor/b64/), [public-domain notice](plugins/digest/vendor/b64/LICENSE) | Separate encoder and decoder copy; the encoder disables line wrapping, writes a terminating NUL, and no longer increments the unused counter. |
| RSA MD5 | [md5.cpp](plugins/digest/vendor/md5/md5.cpp), [md5.h](plugins/digest/vendor/md5/md5.h); RSA notice in both files | C++ implementation **derived from the RSA Data Security, Inc. MD5 Message-Digest Algorithm**. Its notice requires specified identification in material mentioning or referencing the software or derivative, and retention of the notices. |
| CRC-32 | [crc_32.cpp](plugins/digest/vendor/crc/crc_32.cpp); Gary S. Brown's unrestricted-use notice in the file | Adapted as a checksum implementation. |
| CRC-16 | [crc_16.cpp](plugins/digest/vendor/crc/crc_16.cpp) | `crc16` closely matches [SNIPPETS' crc_16.c](https://github.com/vonj/snippets.org/blob/1cb6f61fc2352e7928f2f106478b6eef13b1a9d2/crc_16.c), without a clear per-file license; `crc16x` resembles a [Sunshine CRC example](https://www.sunshine2k.de/articles/coding/crc/understanding_crc.html#ch5). Provenance and rights remain unconfirmed. |
| Glob matcher | [FS.cpp](plugins/glob/vendor/FS.cpp), [FS.hpp](plugins/glob/vendor/FS.hpp) | `pmatch` adapts [Linux lib/glob.c](https://github.com/torvalds/linux/blob/0a6070839b1ef276d5b05bedfb787743e140fb17/lib/glob.c), using its MIT license option; the upstream file names no copyright holder. The adaptation supports only `*`, retains the plugin's root and hidden-name rules, and corrects backtracking. The earlier Stack Overflow-derived matcher remains in Git history, but not in the current files. The origin of the remaining path and directory code is unconfirmed. |
| Image-size reader | [img-size.cpp](plugins/img-size/src/img-size.cpp) | Closely matches a [cplusplus.com forum post](https://cplusplus.com/forum/beginner/45217/#msg245385) whose poster found it elsewhere. The local public-domain assumption is unconfirmed; [GraphicSize](https://github.com/jmjatlanta/GraphicSize) also flags its origin as a licensing concern. Local changes include file-read failure checks. |
| Windows getopt | [getopt.c](plugins/sassc/win/posix/getopt.c), [getopt.h](plugins/sassc/win/posix/getopt.h) | Includes Todd C. Miller's permissive notice and the NetBSD BSD-2-Clause notice; the header identifies public-domain material. Preserve the applicable notices. |
| [Devel::PPPort](https://metacpan.org/pod/Devel::PPPort) | [ppport.h](ppport.h), [lib/CSS/ppport.h](lib/CSS/ppport.h); same terms as Perl itself | Generated portability headers, versions 3.45 and 3.19 respectively. Their terms are not replaced by this project's MIT license. |

## Test and development dependencies

The vendored [Sass specification](t/sass-spec/) is covered by its own
[MIT license](t/sass-spec/LICENSE). Its npm dependencies are described by
[package.json](t/sass-spec/package.json) and
[package-lock.json](t/sass-spec/package-lock.json); installed dependencies
are not themselves accounted for by this inventory. If distributing them,
review and include their applicable licenses and notices separately.

## Compatibility and outstanding checks

- MIT, Apache-2.0, BSD, zlib, CC0 and the stated public-domain dedications
  generally permit use in a larger MIT-licensed project, subject to their own
  terms. Apache and BSD distribution notices, zlib alteration marking, and the
  jurisdiction-dependent effect of public-domain dedication still matter.
- MPL-2.0 is file-level copyleft: the rest of the project can remain MIT, but
  covered files and modifications cannot simply be relicensed as MIT.
- The RSA MD5 identification conditions and Perl portability-header terms
  need to be respected independently of the MIT license. The TAP-driver
  exception requires a distributed Autoconf-generated configuration script;
  the tracked checkout has `configure.ac`, but no generated `configure`.
  Verify each release against the exception or the driver's GPL terms.
- Establish the redistribution terms of CRC-16 and the image-size reader
  before asserting that the checkout is MIT-compatible, and confirm the origin
  of the remaining glob-plugin code. Audit actual source and binary release
  contents; this inventory alone does not establish release compliance. The
  current [CPAN metadata](META.json) and [Makefile.PL](Makefile.PL) declare MIT
  only and should be reviewed in light of the bundled material.
