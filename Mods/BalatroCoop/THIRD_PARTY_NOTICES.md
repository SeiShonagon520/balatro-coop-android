# Third-party notices

Balatro is required and is not distributed by this project. No game executable, LuaJIT DLL, game asset, Steamodded source archive or Lovely binary is embedded in these mod packages or committed to this source tree.

Networking uses the LuaSocket already compiled into LÖVE 11.5. LuaSocket was created by Diego Nehab and contributors and is under the MIT license. LÖVE is by the LÖVE development team under the zlib license; LuaJIT is by Mike Pall and contributors under the MIT license. Their bundled versions and full notices are supplied with the game/runtime. Upstream reference: https://github.com/love2d/love/tree/11.5/src/libraries/luasocket . No external `socket.core` DLL is redistributed or loaded from a vendor directory by this release.

The installer downloads Steamodded from https://github.com/Steamodded/smods (GPL-3.0) and Lovely from https://github.com/ethangreen-dev/lovely-injector (see that release's upstream license). Steamodded is installed with its upstream LICENSE intact. Dependency downloads are version-pinned and SHA-256 checked using `dependencies.lock.json`; they are not included in the installer payload. The project does not claim ownership of these dependencies.

The package icon is original project vector artwork in `assets/icon.svg`; it contains no extracted Balatro art. NSIS generates the Windows installer; NSIS licensing information is available at https://nsis.sourceforge.io/License .
