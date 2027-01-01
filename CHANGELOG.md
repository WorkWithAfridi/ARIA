# Changelog

All notable changes to ARIA. Generated from commit messages by [git-cliff](https://git-cliff.org).

## [1.10.0] - 2027-01-01

### Features

- **web:** Tell the embedding page when the rail is in view ([af358c6](https://github.com/WorkWithAfridi/ARIA/commit/af358c6d8fff3cc7da1ab769bbf967221f75645e))

### Bug fixes

- **desktop:** Keep Install app at the right edge of the top bar ([cb96aad](https://github.com/WorkWithAfridi/ARIA/commit/cb96aad243cb102b65f74373fd01baa7697aab01))

## [1.9.1] - 2027-01-01

### Bug fixes

- **web:** Replace visitor IDs the player refuses ([588c526](https://github.com/WorkWithAfridi/ARIA/commit/588c526777b4c79b6e637736a0613cade5e91bae))

### Documentation

- **web:** Record the live GitHub Pages deployment ([2b80e07](https://github.com/WorkWithAfridi/ARIA/commit/2b80e072966c5230732689aff20f7107bc8a011c))
- **readme:** Link the web version ([67969cf](https://github.com/WorkWithAfridi/ARIA/commit/67969cf7b72f2411a18d53eea5738676cbb8706d))

### Maintenance

- **ci:** Bump actions/download-artifact from 4 to 8 ([74635c1](https://github.com/WorkWithAfridi/ARIA/commit/74635c1bfb524bd3805a7fdfb11d711c092b1d3c))
- **ci:** Merge #4, bump actions/download-artifact from 4 to 8 ([89cbf6a](https://github.com/WorkWithAfridi/ARIA/commit/89cbf6a0d38d971c9acc7ee8a85a32e154a3b671))
- **ci:** Bump actions/checkout from 4 to 7 ([851ac31](https://github.com/WorkWithAfridi/ARIA/commit/851ac31b29038ce62da30757fb33d1842a00957b))
- **ci:** Merge #5, bump actions/checkout from 4 to 7 ([13dc549](https://github.com/WorkWithAfridi/ARIA/commit/13dc54905b0eb2b89b80ee082111d2ae161f3c76))
- **ci:** Bump softprops/action-gh-release from 2 to 3 ([7665910](https://github.com/WorkWithAfridi/ARIA/commit/7665910487230f0a15e09cc5cea78e30b0a5a4c1))
- **ci:** Merge #6, bump softprops/action-gh-release from 2 to 3 ([cd0240c](https://github.com/WorkWithAfridi/ARIA/commit/cd0240cd1a720edb0b7a836af90339e95eac8d99))
- **ci:** Bump actions/setup-java from 4 to 6 ([43089e1](https://github.com/WorkWithAfridi/ARIA/commit/43089e10ebbe6cfe11a7a08387ce8e5fc3dcf970))
- **ci:** Use the open-source Gradle cache ([a47fc58](https://github.com/WorkWithAfridi/ARIA/commit/a47fc58da29d26d25f0f3a5f8d683e8e7eed3bf4))
- **ci:** Resolve the setup-java 6 merge in the workflows ([50dceaa](https://github.com/WorkWithAfridi/ARIA/commit/50dceaaf756c7a221725627312da8ddd98cf61a6))
- **ci:** Bump gradle/actions from 4 to 6 ([41e621f](https://github.com/WorkWithAfridi/ARIA/commit/41e621fc53f83db6115bceab587a36aedf6e8c2a))
- **ci:** Merge #8, bump gradle/actions from 4 to 6 ([49b481a](https://github.com/WorkWithAfridi/ARIA/commit/49b481a450e8b72e163672cea702a7007bd67d0a))
- **ci:** Use the open-source Gradle cache ([ad8ca84](https://github.com/WorkWithAfridi/ARIA/commit/ad8ca846487788a8659a44285f55c0fdd8c94ace))

## [1.9.0] - 2027-01-01

### Features

- **motion:** Add reveal cascade, scroll parallax and press scale ([79a1b87](https://github.com/WorkWithAfridi/ARIA/commit/79a1b87edcf1d9180c9f18a172af0b49e2eeeef3))
- **core:** Compile the shared core for the browser ([aa4e120](https://github.com/WorkWithAfridi/ARIA/commit/aa4e120fb822e5dc4abbf89f877f308c9dab5fc1))
- **web:** Reach YouTube from the page ([8c2e8ae](https://github.com/WorkWithAfridi/ARIA/commit/8c2e8ae4fe0ca83af93a983d70a339080167a3a7))
- **audio:** Volume control on the just_audio engine ([d95f1ac](https://github.com/WorkWithAfridi/ARIA/commit/d95f1accf7feba8c2b05bd4b37e7ae588bb9106e))
- **web:** Run the app on the page core ([a8d74cd](https://github.com/WorkWithAfridi/ARIA/commit/a8d74cd8816103a8816e869a8ec43791b3f25eba))
- **web:** Hide the equalizer and downloads in the browser ([893e840](https://github.com/WorkWithAfridi/ARIA/commit/893e8400009caa1664886ce6310a41c815535ca7))
- **recommend:** Add a shared recommendation engine with quality tests ([80a0fc6](https://github.com/WorkWithAfridi/ARIA/commit/80a0fc62ed6d98926bac1bee6b13f6a7d52f60d5))
- **recommend:** Run the queue, Home and Explore on one engine ([76be69d](https://github.com/WorkWithAfridi/ARIA/commit/76be69d0197e41c4ff9ec7cb760be2b2271991a9))
- **ui:** Steer recommendations from the queue and Your taste ([8d5f68e](https://github.com/WorkWithAfridi/ARIA/commit/8d5f68e2216a14631feff133c36547f504e4e319))
- **web:** Offer the installable app in the browser ([dc30e61](https://github.com/WorkWithAfridi/ARIA/commit/dc30e6110863a7a5ffe05cdda12fd2e322a1cc55))
- **web:** Embed mode with a mini player for the portfolio ([f82116f](https://github.com/WorkWithAfridi/ARIA/commit/f82116f657c19438b6c1e9044f691ca8e72d9f78))

### Bug fixes

- **web:** Let the libmpv engines compile for the browser ([c6cf09a](https://github.com/WorkWithAfridi/ARIA/commit/c6cf09a977e3eb6fd146cd20f5d7c513405d143a))
- **catalog:** Continue a radio through the watch queue endpoint ([b9723d6](https://github.com/WorkWithAfridi/ARIA/commit/b9723d6a8f557a76c900a8d59dc8dc4e6acaf5dd))

### Design

- **nav:** Shared-axis tab switch and depth on page push ([773f4c4](https://github.com/WorkWithAfridi/ARIA/commit/773f4c421f23b0304889c9e2b505cabdc439ef8e))
- **motion:** Cascade screens, recede collection headers, press rows ([d7d556d](https://github.com/WorkWithAfridi/ARIA/commit/d7d556dbca8dc255dd37d25b93094643041de0b7))

### Documentation

- **readme:** Stop the downloads badge caching an error for an hour ([f78088a](https://github.com/WorkWithAfridi/ARIA/commit/f78088a97c107df19efca3e1be4252fdab7f9bfa))
- **design:** Document reveal, parallax and new transitions ([791514d](https://github.com/WorkWithAfridi/ARIA/commit/791514dd67e4086fc7f043ea83311963e9a8432e))
- **web:** Describe the browser build ([66782b0](https://github.com/WorkWithAfridi/ARIA/commit/66782b00fce922ad8e57577277c0bc93a921c658))
- **recommender:** Plan one engine for the queue, Home and Explore ([dbb473c](https://github.com/WorkWithAfridi/ARIA/commit/dbb473cd3df839086ef1f08ffc0c82e0ae72e5d4))
- **recommender:** Record what was built and measured ([481d2e1](https://github.com/WorkWithAfridi/ARIA/commit/481d2e194b16db023aa0817c3ddd1a2de1e258ce))
- **web:** Plan "Install app" and the portfolio mini player ([4bff128](https://github.com/WorkWithAfridi/ARIA/commit/4bff128e1e58d0f98a416f53ba5b48589615e87e))
- **readme:** List the web version as ready ([8b64d31](https://github.com/WorkWithAfridi/ARIA/commit/8b64d31363c304ae054324e1ba8afb1bfffc8f41))
- **web:** Describe hosting, embed mode and Install app ([4a45b9a](https://github.com/WorkWithAfridi/ARIA/commit/4a45b9a34672e8cbc043cb4bd4a4beb14529ecd2))

### Build and CI

- **web:** Publish the browser build to GitHub Pages ([e789f29](https://github.com/WorkWithAfridi/ARIA/commit/e789f297dde367018664e79e78ddd72f16def2ad))

## [1.8.1] - 2026-12-27

### Features

- **macos:** Send the notch player its state and settings ([ce55fc8](https://github.com/WorkWithAfridi/ARIA/commit/ce55fc886ad9a3e65a129aef4aed557b592530f8))
- **macos:** Show a player in the MacBook notch ([c007c05](https://github.com/WorkWithAfridi/ARIA/commit/c007c0554d6f2da6bf9e4a57242811596f22d7d9))
- **macos:** Ship the notch player as stable ([c7b5328](https://github.com/WorkWithAfridi/ARIA/commit/c7b53286d6637725dee9d02a5b92c6a728990240))
- **tv:** Search artists and songs in onboarding ([0693382](https://github.com/WorkWithAfridi/ARIA/commit/069338217489a90290d32f4e8b8eb7c266c016e4))

### Bug fixes

- **tv:** Keep the search keyboard open until it closes ([682da8a](https://github.com/WorkWithAfridi/ARIA/commit/682da8a14ddc2697d18177d42306e91ba53b62b3))
- **tv:** Enter a region at its start from a wide element ([c12eb12](https://github.com/WorkWithAfridi/ARIA/commit/c12eb12f1c0ba2d5a1d6caa6b8a3d559738f701c))

### Documentation

- **design:** Rename ARIA Studio to ZORA Studio ([5e1558c](https://github.com/WorkWithAfridi/ARIA/commit/5e1558ca5d498b3cd5acde1d6b3429163c1cb606))
- **macos:** Document the notch player ([f6f7427](https://github.com/WorkWithAfridi/ARIA/commit/f6f7427653d4f2697a1758226f5341aa751e450c))
- **tv:** Record the keyboard fix and onboarding search ([91079f6](https://github.com/WorkWithAfridi/ARIA/commit/91079f695deb9159bd720642b17281ce85cd465c))
- **screenshots:** Add Google TV, Android phone and notch captures ([a38d6bc](https://github.com/WorkWithAfridi/ARIA/commit/a38d6bce0a5702102d21ca33d43319ed4dece3c2))
- **readme:** Add TV, notch and mobile social posts ([70e3ece](https://github.com/WorkWithAfridi/ARIA/commit/70e3ece1dea9a2f67eb9215bd0b58d7766934709))

### Maintenance

- **design:** Install the zora-studio design skill ([b0cc9b2](https://github.com/WorkWithAfridi/ARIA/commit/b0cc9b28980a53c7fe67be0ab32f02a99f30202f))
- **macos:** Let notch snapshots wait for a song under way ([35a562a](https://github.com/WorkWithAfridi/ARIA/commit/35a562a52d8a8545f1dec90e5cc843014217fac7))

## [1.8.0] - 2026-12-26

### Features

- **library:** Play FLAC and other music files on the device (Android preview) ([76a9e4a](https://github.com/WorkWithAfridi/ARIA/commit/76a9e4ac1168c39e2e80861fdead2de22cef2231))
- **library:** Show album covers for files on the device ([e950c45](https://github.com/WorkWithAfridi/ARIA/commit/e950c45b90eab2516d2f152f01a70637ed33a3d6))
- **library:** List the albums and artists of files on the device ([bd24659](https://github.com/WorkWithAfridi/ARIA/commit/bd246597d0c7db4d8e840d446834c363dedb705a))
- **search:** Find files on the device and mark local rows ([29d2d4d](https://github.com/WorkWithAfridi/ARIA/commit/29d2d4da0216bf26ec195775361722f8f2a4ed39))
- **audio:** Read tags and ReplayGain from local files ([1c5604f](https://github.com/WorkWithAfridi/ARIA/commit/1c5604f66eb360280ef8f3d00a197eae9ab6b6f0))
- **library:** Local music folders on Windows (preview) ([5dc4034](https://github.com/WorkWithAfridi/ARIA/commit/5dc403437542f69b637e98a28bbaf58d394e59b4))
- **playback:** Resolve streams through a provider chain with failover ([3e1e6fe](https://github.com/WorkWithAfridi/ARIA/commit/3e1e6fe1a24d0f6ea7223299220fd37736269b6c))
- **updates:** Stream provider kill switch in update.json ([bf0ee8c](https://github.com/WorkWithAfridi/ARIA/commit/bf0ee8c125d150da3e8a228fa5cb5717da53b1ed))
- **core:** NewPipeExtractor as a second YouTube engine ([e02ff9a](https://github.com/WorkWithAfridi/ARIA/commit/e02ff9ac13437578b91a96aa7a85551178c0be96))
- **core:** Top artists from the YouTube Music charts by country ([b70608b](https://github.com/WorkWithAfridi/ARIA/commit/b70608b08e19dfff7ed4c37da9cf546a5e960929))
- **downloads:** Ask for notifications when the first download starts ([ba04c1c](https://github.com/WorkWithAfridi/ARIA/commit/ba04c1c3fcebc819a551f9cd9d2828dfd97a6618))
- **onboarding:** Two steps and a Trending worldwide artist picker ([ea8cf15](https://github.com/WorkWithAfridi/ARIA/commit/ea8cf15fca49b4992f8ae53a2b1eeba712153202))
- **lyrics:** Shift lyrics that run early or late ([61a172f](https://github.com/WorkWithAfridi/ARIA/commit/61a172ffd9cc6fd1e02f257e074348e3c6e540ab))
- **platform:** Release local files and music sources ([a19a780](https://github.com/WorkWithAfridi/ARIA/commit/a19a7801cddb6be2f2f771e26b427872a2b2cd16))
- **platform:** Port local files, downloads and audio to macOS and iOS ([d653e3b](https://github.com/WorkWithAfridi/ARIA/commit/d653e3b16b70c02efb7146ae8888626ac14c1596))
- **platform:** Release the macOS and iOS ports before device checks ([3ae4984](https://github.com/WorkWithAfridi/ARIA/commit/3ae4984bf6d5aa9f5ecb8f42d5ea1cb79d91036c))
- **lyrics:** Time lyrics per song only ([8ae643f](https://github.com/WorkWithAfridi/ARIA/commit/8ae643ff1fc66a7b60aa196c207354ad92a0c3a7))
- **player:** Swipe down anywhere on the player to close it ([773c447](https://github.com/WorkWithAfridi/ARIA/commit/773c447d3a645217a6d6034fdab96e0eb4af130a))
- **artists:** Choose which artist to open when a song credits several ([6db0606](https://github.com/WorkWithAfridi/ARIA/commit/6db06069db089c41de89c1ae686566763dc4fe4a))
- **ios:** Download songs on iOS, in the background and out of iCloud ([d09712c](https://github.com/WorkWithAfridi/ARIA/commit/d09712cfbb733b115919e8f7e825dd693026f94d))
- **tv:** TV form factor, flags and device detection ([9cc904c](https://github.com/WorkWithAfridi/ARIA/commit/9cc904c5edbee30628ad29fb842e19aa29a8f577))
- **tv:** Interface setting and the TvLayout shell choice ([0ff381c](https://github.com/WorkWithAfridi/ARIA/commit/0ff381c921c13b365886769eff1f8adf14a442f4))
- **tv:** Remote focus system with focus memory and lazy shelves ([7c43883](https://github.com/WorkWithAfridi/ARIA/commit/7c438839bae36f139d7b93286c9b31f1a8edf1f3))
- **downloads:** Choose the download folder on macOS and Windows ([1324142](https://github.com/WorkWithAfridi/ARIA/commit/132414226528836a78413f431f586b8676f099dc))
- **platform:** Release the download folder on macOS and Windows ([2e0fc10](https://github.com/WorkWithAfridi/ARIA/commit/2e0fc10f13fa15baa75c886f1d23a72aae8faed8))
- **tv:** Voice search and screen hold over aria/tv ([24cd532](https://github.com/WorkWithAfridi/ARIA/commit/24cd5326e54f8ce589811f3f929606f43d718164))
- **tv:** TV shell and screens for the remote ([17a932d](https://github.com/WorkWithAfridi/ARIA/commit/17a932de9ab4d248761fa303f377ffcbb734ebfe))
- **tv:** Now-playing screensaver from the media session ([b5c7fb0](https://github.com/WorkWithAfridi/ARIA/commit/b5c7fb0476275ba7bf60e2462255d3366a48e348))
- **tv:** Send searches, playlist links and backups from a phone ([7d1a9d7](https://github.com/WorkWithAfridi/ARIA/commit/7d1a9d7feb86da9750625ea7b61165ffe8350a79))
- **tv:** Ship the TV interface and remote input as stable ([eca0d9b](https://github.com/WorkWithAfridi/ARIA/commit/eca0d9ba73b9795a5082ab1dea5ee57d428b4e84))

### Bug fixes

- **playback:** Catalog matches must credit the song's artist ([097f0a2](https://github.com/WorkWithAfridi/ARIA/commit/097f0a237261d6239b3044962fd1b67a025caca6))
- **settings:** Source settings dialog owns its text controllers ([296bf42](https://github.com/WorkWithAfridi/ARIA/commit/296bf42feb66d4d2cbbacbad285beb550438e80f))
- **android:** Keep rules so release builds pass R8 with NewPipe ([2804dfd](https://github.com/WorkWithAfridi/ARIA/commit/2804dfd558dbaacbf0b75785b8877e7590c57fbd))
- **windows:** Replace the bundled sidecar on every build ([86b55a6](https://github.com/WorkWithAfridi/ARIA/commit/86b55a6efd35a87a9673c92bdddd79614a3ebb25))
- **ios:** Refuse pod install without AriaCore.xcframework ([2fd5c6e](https://github.com/WorkWithAfridi/ARIA/commit/2fd5c6e6e3752a1ae80cc2251ab3b592d0477677))
- **audio:** Tell an audio output failure from a broken stream ([432e1fd](https://github.com/WorkWithAfridi/ARIA/commit/432e1fdeb97f1c956b8621b9f9c983541ff507e4))
- **ios:** Find the app container when Dart sees no environment ([f07dd69](https://github.com/WorkWithAfridi/ARIA/commit/f07dd696fd64fcc8a81a7766791993f4690d5ef8))
- **downloads:** Show Download actions only where downloads exist ([757244b](https://github.com/WorkWithAfridi/ARIA/commit/757244b5b0e4dc346091c669839d6f3db0384640))
- **downloads:** Fall back to the direct stream when sources give none ([fa57eae](https://github.com/WorkWithAfridi/ARIA/commit/fa57eae30c32773447ef2ada896324da3849f7d0))
- **desktop:** Open the artist from the now playing bar ([ff84bba](https://github.com/WorkWithAfridi/ARIA/commit/ff84bbaf4a34b8650f94bf1fbedafc5f72fb403d))
- **macos:** Draw the app icon on Apple's grid ([51d17f4](https://github.com/WorkWithAfridi/ARIA/commit/51d17f42f68de6d5f2c05a04b75cc4fcf66ad03b))

### Design

- **settings:** Music sources page and "Try another source" ([3fff175](https://github.com/WorkWithAfridi/ARIA/commit/3fff175afcbb4364649f16a8edf3704ea307a862))
- **player:** Say which source plays next after one fails ([4a50f30](https://github.com/WorkWithAfridi/ARIA/commit/4a50f30aebb6186bdd93708f33eaf99e0346fb65))
- **branding:** Monochrome demo covers ([f4c254d](https://github.com/WorkWithAfridi/ARIA/commit/f4c254ddbb7d754c139bc0d389203857cbb401ff))
- **onboarding:** Drop import and restore from the welcome ([d3697ec](https://github.com/WorkWithAfridi/ARIA/commit/d3697ec59edafaaa62b1afde2faeee4ff1f55645))
- **player:** Show Start radio on the player screen ([83c8bc3](https://github.com/WorkWithAfridi/ARIA/commit/83c8bc3f61f4157868b26009cb7413128b46ba28))
- **lyrics:** Put lyrics timing in plain sight on the lyrics screen ([c3ba3e2](https://github.com/WorkWithAfridi/ARIA/commit/c3ba3e2f36092ce0364176ad1abc7103f7b95d89))
- **player:** Smaller cover and a quiet secondary row with radio ([8884446](https://github.com/WorkWithAfridi/ARIA/commit/88844464b67d43731c731de00d9d83262a0e8048))
- **mini-player:** Float the mini player as frosted glass above the bar ([080f7ba](https://github.com/WorkWithAfridi/ARIA/commit/080f7baef21f6c87dbbb80fdbf53b7c7c35797f8))
- **layout:** Run sideways rows edge to edge ([b7b2245](https://github.com/WorkWithAfridi/ARIA/commit/b7b22456681fb76a8a460b8b097565c245e40062))
- **layout:** Edge-to-edge rows on every platform's frame ([0e41cdd](https://github.com/WorkWithAfridi/ARIA/commit/0e41cdd6d29a5d66fbd858702de7c190a228b024))
- **dialogs:** One Studio dialog for every popup ([98547fd](https://github.com/WorkWithAfridi/ARIA/commit/98547fdb353869e0eff2ae16d05025a7c0d99cee))
- **lyrics:** Even padding on the timing button when its label wraps ([d5d7bdf](https://github.com/WorkWithAfridi/ARIA/commit/d5d7bdf182e7cd602e911d6b1109f0a8aa0c047f))
- **player:** Centred two-column desktop full-screen player ([25f8e78](https://github.com/WorkWithAfridi/ARIA/commit/25f8e7894e175a3b822e16f1b4c550f6d1803943))
- **tv:** Draw the TV interface at half scale ([afa90a4](https://github.com/WorkWithAfridi/ARIA/commit/afa90a437152b394a38a8258428f23a9aa7c8b62))
- **tv:** Centre rail icons and keep page headers clear of the chip ([d843917](https://github.com/WorkWithAfridi/ARIA/commit/d8439172eb62701467f92542fc72024336c854e1))
- **tv:** Show the ARIA wordmark in the open rail ([437f075](https://github.com/WorkWithAfridi/ARIA/commit/437f075927019693ca1782928c086d26db847095))

### Performance

- **tv:** No live blur and a smaller image cache on weak TVs ([d23bb6c](https://github.com/WorkWithAfridi/ARIA/commit/d23bb6c2d07deafc85032d3e93929aa15de47fc6))

### Refactoring

- Isolate listening models and scope playback rebuilds ([d01ebda](https://github.com/WorkWithAfridi/ARIA/commit/d01ebdac1ed9e04a6b22222b90a5719ec632e78c))
- Give music domain an independent Dart library ([ad39418](https://github.com/WorkWithAfridi/ARIA/commit/ad3941809d367aaff0772ff3bf79e8a244439365))
- Inject settings and platform adapters into feature ViewModels ([66dc076](https://github.com/WorkWithAfridi/ARIA/commit/66dc0766c066005f5e7c946cd87283d0e5986f35))
- Split session coordination and enforce MVVM boundaries ([6c140d1](https://github.com/WorkWithAfridi/ARIA/commit/6c140d1201af2cd04e786d54eb86df9344a8bd23))

### Documentation

- **readme:** Refresh the downloads badge ([0548fc1](https://github.com/WorkWithAfridi/ARIA/commit/0548fc1accf0df96bbf9c1fb86e471043129ca0a))
- **audio:** Plan local FLAC playback on Android (H4a) ([1c9924a](https://github.com/WorkWithAfridi/ARIA/commit/1c9924a4a32defaf8661369d438283845235e331))
- **audio:** Record what H4b built and what is left ([acdf2de](https://github.com/WorkWithAfridi/ARIA/commit/acdf2de87923e3d0d754bb1d77c5ef11ff35073b))
- **streaming:** Plan backup stream providers and failover ([344c875](https://github.com/WorkWithAfridi/ARIA/commit/344c875bfdc301a958291c3bd78b4364a6c4cd1b))
- **streaming:** Record what the provider chain built and what is open ([0082888](https://github.com/WorkWithAfridi/ARIA/commit/0082888a7bc93b3bfcd02916e262ae134fbf0ad4))
- **onboarding:** Plan a shorter flow with trending artists worldwide ([919172e](https://github.com/WorkWithAfridi/ARIA/commit/919172eda8756f7e56f561acb49feb38807d3a6a))
- **onboarding:** Record what revision 2 built ([108d9b6](https://github.com/WorkWithAfridi/ARIA/commit/108d9b6143e84b02790aee5252b9175905a11eff))
- **lyrics:** Plan lyrics timing and record what L1 built ([22a5432](https://github.com/WorkWithAfridi/ARIA/commit/22a543252ae29a9f2b72cd4dbeea4ebfdbab86b8))
- **tv:** Plan the Android TV port and the remote focus system ([9648f10](https://github.com/WorkWithAfridi/ARIA/commit/9648f102a3180581d508dd0851c812a7b58d9f22))
- **tv:** Record T1–T7, the TV components and tokens, and pending device checks ([3407529](https://github.com/WorkWithAfridi/ARIA/commit/34075299404c351279da8d73820c8205b42f04d3))
- **readme:** List Android TV as a platform and how to build and test it ([6adf3f0](https://github.com/WorkWithAfridi/ARIA/commit/6adf3f0a8350c6d2d4c7e330e1f14401e200e2c2))
- **readme:** Mark Android TV as ready ([a98b00f](https://github.com/WorkWithAfridi/ARIA/commit/a98b00f597d12312655eeb4261ced8b8f19f3fea))

### Tests

- **platform:** Require a reason for every platform gap ([9f759a0](https://github.com/WorkWithAfridi/ARIA/commit/9f759a0d8db4951b7574f321bc39f99bb01b905d))

### Build and CI

- **tv:** TV APK manifest overlay and launcher banner ([c300802](https://github.com/WorkWithAfridi/ARIA/commit/c3008024589a3be5026cef1118706535717dc351))
- **tv:** Publish the TV APK and bundle with each release ([6157fd7](https://github.com/WorkWithAfridi/ARIA/commit/6157fd7f59714dc24a3c527f579e60ea4558453a))
- **tv:** Build, check and keep the TV APK on every push and PR ([935448d](https://github.com/WorkWithAfridi/ARIA/commit/935448d4a4dd0f058f7d28081bd08b68363b7d51))

### Maintenance

- **playback:** Remove the Jamendo provider ([6cddd91](https://github.com/WorkWithAfridi/ARIA/commit/6cddd91d4d46606ef870bd093cb73aeb90e8333c))
- **ios,macos:** Update pod lockfiles and Xcode project from local builds ([59ee8ba](https://github.com/WorkWithAfridi/ARIA/commit/59ee8ba6f1b3bb852c20b25e3fdb5a7bc2b9de69))

## [1.7.0] - 2026-12-24

### Features

- **taste:** Learn song embeddings on device and rank Home with them ([04a9e79](https://github.com/WorkWithAfridi/ARIA/commit/04a9e7945de613250f6618983e16ec8ee86090e0))
- **import:** Import YouTube and YouTube Music playlists into the library ([616888f](https://github.com/WorkWithAfridi/ARIA/commit/616888f5607096398fee1575b67c25969a8b6c27))
- **import:** Import Spotify playlists and pasted song lists ([1eb2ef4](https://github.com/WorkWithAfridi/ARIA/commit/1eb2ef4406c3931726fcc54d00bf737ae629cd88))
- **taste:** Learn Home ranking from listening and rank autoplay by taste ([9f80cbc](https://github.com/WorkWithAfridi/ARIA/commit/9f80cbcff0a7ef093f167ae1efe1443af558ad4d))
- **discord:** Show what's playing on the listener's Discord profile ([b29e18b](https://github.com/WorkWithAfridi/ARIA/commit/b29e18be297ed22f9ae43e637f1b327d5321832b))
- **discord:** Build in the ARIA Discord application id ([8313143](https://github.com/WorkWithAfridi/ARIA/commit/8313143211bbc5d2e0e3d075852060272fd91d00))
- **discord:** Ship Rich Presence on Windows, macOS and Linux ([6f06f64](https://github.com/WorkWithAfridi/ARIA/commit/6f06f64ee673370c6c589e4ceac9eccf9257ebf6))

### Bug fixes

- **branding:** Title the Linux window ARIA ([140bc43](https://github.com/WorkWithAfridi/ARIA/commit/140bc437575d97ca9010b762ca1bb3b2fa23b250))

### Documentation

- **discord:** Add the ARIA art assets for Rich Presence ([afe3576](https://github.com/WorkWithAfridi/ARIA/commit/afe3576b0db66223e2ed4e1a54177f15b0d366fd))
- **readme:** Show the ARIA social posts in place of per-platform screenshots ([b5af025](https://github.com/WorkWithAfridi/ARIA/commit/b5af0254a9db799c7593fe67ddb5403fae6d0764))

### Build and CI

- **ios:** Stop running the iOS check on pushes to main ([20933fe](https://github.com/WorkWithAfridi/ARIA/commit/20933fe84372c5c810199fae48b4fc5ab564b769))
- **macos:** Skip the packaged macOS build on pushes to main ([b6a0188](https://github.com/WorkWithAfridi/ARIA/commit/b6a0188baa15648b1c5ee08b52152f67058e05b0))
- **release:** Fail the Android release unless APKs carry the ARIA key ([f493562](https://github.com/WorkWithAfridi/ARIA/commit/f4935626f81144a52b0fc0609d55f80e6b63ca97))
- **release:** Publish Android and Windows when no macOS runner is free ([03fafb7](https://github.com/WorkWithAfridi/ARIA/commit/03fafb7a631496b4c425d4efe741251c1f0ece54))

### Maintenance

- **branding:** Rename Stillwave to ARIA with a black-and-white identity ([1605f17](https://github.com/WorkWithAfridi/ARIA/commit/1605f17781359d6f26b03cb3192e3b1af6234e95))

## [1.6.0] - 2026-12-23

### Features

- **ios:** Build the shared core for iOS with Kotlin/Native ([ff84bc9](https://github.com/WorkWithAfridi/ARIA/commit/ff84bc9c9484be42efcf308fac43c6307750c79b))
- **ios:** Add the iOS host: catalog bridge, Now Playing, audio session ([14368d9](https://github.com/WorkWithAfridi/ARIA/commit/14368d97d61769b0653e76e8f7b6b6da39f44ab5))
- **ios:** Preview the shared core and libmpv playback on iOS ([28170a6](https://github.com/WorkWithAfridi/ARIA/commit/28170a686eebf64facc98223f69675f4d1a2bc99))
- **ios:** Ship the iOS features in release builds ([d3f5ba4](https://github.com/WorkWithAfridi/ARIA/commit/d3f5ba4394e9cc25047c7b6af275281d818bd235))

### Bug fixes

- **ios:** Play Explore previews through the libmpv pool ([b5625c2](https://github.com/WorkWithAfridi/ARIA/commit/b5625c20ea46c0506bbbc8781ccffb13b7303f3c))
- **ios:** Give one Explore clip at a time the audio output ([4892dff](https://github.com/WorkWithAfridi/ARIA/commit/4892dff46f93e02ca816e4b8d679e649671bc8c6))
- **desktop:** Subscribe to BotGuard browser events before loading the page ([397e2ec](https://github.com/WorkWithAfridi/ARIA/commit/397e2ec48f9ed72899e696fe4239740a54fd10d6))

### Refactoring

- **core:** Put the core's JVM runtime pieces behind CoreRuntime ([e8214bb](https://github.com/WorkWithAfridi/ARIA/commit/e8214bb9f74e8e9de213e0cb1a57ec64df5870b3))

### Documentation

- **readme:** Add a macOS badge and split badges into info and platforms ([7f378e2](https://github.com/WorkWithAfridi/ARIA/commit/7f378e214056713c4b6772742bad8e9c60e935d0))
- **readme:** Link the macOS row to the latest release ([65a52c1](https://github.com/WorkWithAfridi/ARIA/commit/65a52c101fcb717aa107da20c03425231bcf2068))
- **readme:** Link the Android and Windows rows to the latest release ([e3a8d73](https://github.com/WorkWithAfridi/ARIA/commit/e3a8d7307d8371b7b972d45e03fd820d10b7fa10))
- **ios:** Add docs/IOS.md and mark iOS as preview ([c9f7f60](https://github.com/WorkWithAfridi/ARIA/commit/c9f7f60b69485d8aab095136d767f6db8f0588a0))
- **ios:** Explain the Xcode build failure after integration tests ([9048354](https://github.com/WorkWithAfridi/ARIA/commit/9048354167fac65847fa9b1ca156fa2a19553128))
- **ios:** Mark iOS as release ready ([8c2bce2](https://github.com/WorkWithAfridi/ARIA/commit/8c2bce2fe55a176f8afe00a1b480d43036fa7211))
- **ios:** Document the IPA release and sideloading ([36c16ab](https://github.com/WorkWithAfridi/ARIA/commit/36c16ab6c3c9f666bbb9658e750b726258422665))
- **readme:** Add an iOS badge and link Downloads to the latest release ([60657d6](https://github.com/WorkWithAfridi/ARIA/commit/60657d687bb4092486b86b42809e96819d9e1325))
- **readme:** Add iOS screenshots and AltStore sideloading steps ([8d57271](https://github.com/WorkWithAfridi/ARIA/commit/8d57271cc66f644b90a802341defbaa36ec4e6fc))

### Build and CI

- **ios:** Add tool/build_ios.sh for unsigned sideload IPAs ([15ca8f9](https://github.com/WorkWithAfridi/ARIA/commit/15ca8f9aa62db2f29ed39652c38dd2b42c9a3f42))
- **ios:** Build the IPA on every PR and attach it to releases ([190efac](https://github.com/WorkWithAfridi/ARIA/commit/190efacc7b0adfd2641e7ca787108c18a48684d2))
- **ios:** Run the iOS check on main only for iOS changes ([e329c9e](https://github.com/WorkWithAfridi/ARIA/commit/e329c9e18e59ca3849b7930a4495fde2f67c2ae9))
- **release:** Add the iOS IPA from a Mac instead of a CI runner ([a8fdab9](https://github.com/WorkWithAfridi/ARIA/commit/a8fdab99d7b5bbc834b32e7630d44e39b8e65bd5))

## [1.5.0] - 2026-12-23

### Features

- **macos:** Stream and play through the desktop sidecar and libmpv ([a82191b](https://github.com/WorkWithAfridi/ARIA/commit/a82191b81d62f61a1b87d9d83c3d853918bfa295))
- **macos:** Desktop shell at preview with a clear title band ([82d76a8](https://github.com/WorkWithAfridi/ARIA/commit/82d76a83025f59ff6e50eb775c1583d5d8758c16))
- **macos:** ⌘ shortcuts and a native menu bar ([bb35ff7](https://github.com/WorkWithAfridi/ARIA/commit/bb35ff7bdc5ad6320351ebb23b00c83ad20f1f9f))
- **design:** Studio tokens, monochrome theme adapter and Inter ([239997a](https://github.com/WorkWithAfridi/ARIA/commit/239997ad86c579e43c5e340b15b06682476d87b1))
- **macos:** Explore clips on the libmpv preview pool ([bc5b09a](https://github.com/WorkWithAfridi/ARIA/commit/bc5b09a3b4da6b384175e1187e1e6f806d2c16d9))
- **macos:** Promote the macOS feature flags to stable ([b6e83a4](https://github.com/WorkWithAfridi/ARIA/commit/b6e83a4eb26263bba764b71277daf587f108ab4d))

### Bug fixes

- **audio:** Automatic headroom off by default ([8779326](https://github.com/WorkWithAfridi/ARIA/commit/8779326b66943331290b36ff8270aa8511cee836))
- **audio:** Recover a stream that ends early instead of skipping ([dc45101](https://github.com/WorkWithAfridi/ARIA/commit/dc45101fcc2b084288bce5575178e99d588ce277))
- **macos:** Stop libmpv players before the app quits ([744ab3a](https://github.com/WorkWithAfridi/ARIA/commit/744ab3ad17f701bbe785d67185d34431f9bbbf31))
- **catalog:** Credit album tracks to artists, not play counts ([acfb8e8](https://github.com/WorkWithAfridi/ARIA/commit/acfb8e89c049a2c0c9532753b31b62dc3b1b0f73))
- **onboarding:** Desktop-correct intro copy, setup and artwork ([6b6b0b1](https://github.com/WorkWithAfridi/ARIA/commit/6b6b0b1b95702fcd068c292d5557f4130f719e1c))
- **desktop:** Lead artist in About the artist, macOS Back tooltip ([3671ea8](https://github.com/WorkWithAfridi/ARIA/commit/3671ea8c64517f9e4afbd91dda51d05d8031d308))

### Design

- **components:** Studio rows, cards, mini player, navigation and motion ([3cc12d4](https://github.com/WorkWithAfridi/ARIA/commit/3cc12d442461ea2294ae3f821d692f1ec37bcaeb))
- **screens:** Studio Home, Now Playing, collections and Search ([dbb2f29](https://github.com/WorkWithAfridi/ARIA/commit/dbb2f29aaa3c8a4f4f9aae84eedc70e18dbb342c))
- **settings:** Artwork ambience preference, desktop toggles and fixes ([300b12b](https://github.com/WorkWithAfridi/ARIA/commit/300b12b33cbabec46c6efe39de5500bea83f83bf))
- **motion:** Press release uses the state duration token ([c15d505](https://github.com/WorkWithAfridi/ARIA/commit/c15d5050334d4f7026b0624baacab84b429f8e0d))

### Refactoring

- **desktop:** Share one desktop host channel and folder lookup ([4d64c1b](https://github.com/WorkWithAfridi/ARIA/commit/4d64c1b988a16ecc5b042e9c28c9c5bfdd87f962))

### Documentation

- **macos:** Audit, parity matrix and plan for the macOS port ([1d8cc7f](https://github.com/WorkWithAfridi/ARIA/commit/1d8cc7f7f6be86f0ea9fa43289c5ffe262fdc3b1))
- **macos:** Log PoTokens and the desktop UI, add decision D7 ([9a86168](https://github.com/WorkWithAfridi/ARIA/commit/9a861689cccdbb610486f2861ab4451d2e11747c))
- **design:** Stillwave Studio design system, governance docs and skills ([1589c9e](https://github.com/WorkWithAfridi/ARIA/commit/1589c9ed446e7aaaa74d109881d9fd0c58003020))
- **macos:** Record the stable promotion ahead of packaging ([cf347ab](https://github.com/WorkWithAfridi/ARIA/commit/cf347ab6c3edc5cdc78fb95a863103b626eadecd))
- **readme:** Refresh the Android screenshots from a release build ([7c70a7b](https://github.com/WorkWithAfridi/ARIA/commit/7c70a7be1ba70d88cc839ebe6363539f9b294350))
- **readme:** Add macOS screenshots from the release build ([7313280](https://github.com/WorkWithAfridi/ARIA/commit/7313280636d695047f86ed9d31fb527e5c8b3ced))
- **macos:** Record the quit crash and walkthrough fixes ([ad63374](https://github.com/WorkWithAfridi/ARIA/commit/ad63374a86768940e79415eee289e301d3db5965))
- **macos:** Document macOS downloads, packaging and release secrets ([d5c5f6a](https://github.com/WorkWithAfridi/ARIA/commit/d5c5f6af76a352a43a88c8f15151dc91543050e3))
- **macos:** Explain Open Anyway and record the Gatekeeper check ([d10e852](https://github.com/WorkWithAfridi/ARIA/commit/d10e8525656e8dd05794f8f570ef3f2f568b11c9))

### Build and CI

- **macos:** Package a self-contained app, DMG and ZIP ([0524648](https://github.com/WorkWithAfridi/ARIA/commit/0524648efdc7f321cade110a6640522acfe0b6bd))
- **macos:** Build macOS in CI and ship it with every release ([d1aedb2](https://github.com/WorkWithAfridi/ARIA/commit/d1aedb2f5f8dcd4f2c535fdd700c4d32929390fd))
- **release:** Give the Open Anyway steps for unnotarized macOS builds ([14cfefe](https://github.com/WorkWithAfridi/ARIA/commit/14cfefe95ab11a71904df175473d784474779335))

### Maintenance

- **agents:** Cover macOS and shared desktop work ([d498bf6](https://github.com/WorkWithAfridi/ARIA/commit/d498bf614f115a5e1b11bf4f785755b817f34daf))

## [1.4.0] - 2026-12-22

### Features

- **updates:** Check GitHub releases and offer the update in the app ([0ce5438](https://github.com/WorkWithAfridi/ARIA/commit/0ce5438764f425e275b455eb78b9570699c7bc45))
- **android:** Download and install updates with PackageInstaller ([7dfb80a](https://github.com/WorkWithAfridi/ARIA/commit/7dfb80a30d1ca581628d733bd1072d508e0dc777))
- **windows:** Start Stillwave again after a silent update ([6a0e609](https://github.com/WorkWithAfridi/ARIA/commit/6a0e609d1b39584295b0900a3aa8c466c7d591b1))

### Documentation

- **updates:** In-app update research, plan and rollout ([f8c9fe5](https://github.com/WorkWithAfridi/ARIA/commit/f8c9fe5c8073f2ceaca65eb8e297636fe1b123e0))

### Build and CI

- **release:** Publish a signed update.json with every release ([343f54b](https://github.com/WorkWithAfridi/ARIA/commit/343f54bf5bca5a35063d889acbf2091b5ec7e519))

## [1.3.0] - 2026-12-22

### Features

- **desktop:** Ship the compact desktop scale on Windows ([5c3e00f](https://github.com/WorkWithAfridi/ARIA/commit/5c3e00fb8f5787e980b0d7d2c87da40acaea089d))

### Bug fixes

- **desktop:** Keep the top bar search field typeable from pushed pages ([6644bfb](https://github.com/WorkWithAfridi/ARIA/commit/6644bfb7d27755804f389b2d0581f0c18ce11e82))

### Documentation

- **audio:** Lossless and hi-fi research and plan ([f8edf55](https://github.com/WorkWithAfridi/ARIA/commit/f8edf55df3779f23a0db73dfb753605c037f6d21))
- **readme:** Add a total downloads badge ([31ac3d5](https://github.com/WorkWithAfridi/ARIA/commit/31ac3d581dd57975c580372142fc453ac4c9e41a))

## [1.2.0] - 2026-12-22

### Features

- **desktop:** Compact scale, icon-only rail and top bar ([ff9a34b](https://github.com/WorkWithAfridi/ARIA/commit/ff9a34b2311ecb9fe125e2acf4985d12c4d237d6))
- **equalizer:** Desktop equalizer with faders, graph and parametric table ([b4cb3a0](https://github.com/WorkWithAfridi/ARIA/commit/b4cb3a0b0f999c3317f6ee3df91510291b6029f2))
- **player:** Tabbed side panel and two-column full player ([3a732db](https://github.com/WorkWithAfridi/ARIA/commit/3a732dbaf3731be2ca0c1faa02d51f47eec8cd28))
- **settings:** Compact settings rows, right pane sub-pages and dialogs ([a321568](https://github.com/WorkWithAfridi/ARIA/commit/a321568994e401eecf9738e054238940285efcc1))
- **desktop:** Compact Library, Search, Explore and onboarding ([623a5d3](https://github.com/WorkWithAfridi/ARIA/commit/623a5d37a0a146b0d500e8454319ee92dabe7aa7))

### Design

- **desktop:** Slide tabs vertically ([f06b77c](https://github.com/WorkWithAfridi/ARIA/commit/f06b77cd9cdf475d081ee8b210db74d1f0125a73))

### Documentation

- **desktop:** Compact desktop design system, plan, audit and status ([2d63c38](https://github.com/WorkWithAfridi/ARIA/commit/2d63c385899862cb02edff290f0c829ff4f6ce76))

### Tests

- **desktop:** Cover the compact shell, equalizer and remaining pages ([b01cc11](https://github.com/WorkWithAfridi/ARIA/commit/b01cc118a8da70e1b1933f35f1ccdfcd9ab5fba8))

## [1.1.0] - 2026-12-21

### Features

- **platform:** Feature flag table so one platform's changes cannot reach another ([483fa9f](https://github.com/WorkWithAfridi/ARIA/commit/483fa9fa0b3b513bebd647bbc084759d0332358d))
- **windows:** Provider sidecar and Dart transport behind the providerSidecar flag ([f386838](https://github.com/WorkWithAfridi/ARIA/commit/f386838df612d3f551bfb21410749e6419a887ab))
- **windows:** Libmpv playback engine behind the mpvEngine flag ([473c797](https://github.com/WorkWithAfridi/ARIA/commit/473c797598c6a3f8a79dd057b94a0c13142b859e))
- **desktop:** Now-playing bar, queue/lyrics panel, shortcuts and context menu ([43435ca](https://github.com/WorkWithAfridi/ARIA/commit/43435ca9354fb78542840a858898932052429bcc))
- **windows:** System media controls, tray, window state and single instance ([aa9c905](https://github.com/WorkWithAfridi/ARIA/commit/aa9c9050afb0953b50384fded0d9e595557505d3))
- **windows:** Downloads in Dart with ranged fetches and ffmpeg MP3 encoding ([138f45b](https://github.com/WorkWithAfridi/ARIA/commit/138f45b4fd31312529a37ffed2f10db70d0f49b1))
- **windows:** Pooled libmpv preview engine for Explore behind pooledPreview ([1164938](https://github.com/WorkWithAfridi/ARIA/commit/116493857f3c6218e8cea0c8aed542a949444fd2))
- **windows:** Audio output picker and taskbar jump list ([372fc9f](https://github.com/WorkWithAfridi/ARIA/commit/372fc9f8d360728da59d632be351ad730128fb3b))
- **windows:** Promote the Windows desktop features to stable ([a0de7bc](https://github.com/WorkWithAfridi/ARIA/commit/a0de7bc6c59f963444056d80c2ee1e08a2748e81))
- **windows:** Backup files through the native file dialogs ([dd8baca](https://github.com/WorkWithAfridi/ARIA/commit/dd8bacad035c6381bd0f2f1c79780461fa95cf01))
- **windows:** Port SABR to the shared core and serve it through the loopback server ([98b37c6](https://github.com/WorkWithAfridi/ARIA/commit/98b37c6640f2a6d3efc6a5cf8b100b06efe9ed4e))
- **windows:** Hidden WebView2 host for BotGuard behind the potoken channel ([845e278](https://github.com/WorkWithAfridi/ARIA/commit/845e278875f8bcd742e686d95e33901f363efb05))
- **windows:** PoToken provider through a hidden WebView2 ([70e7c89](https://github.com/WorkWithAfridi/ARIA/commit/70e7c8983f6b2c40b6feea017a74026e77a68626))
- **desktop:** Input modality, hover widgets and shelf arrows ([5728919](https://github.com/WorkWithAfridi/ARIA/commit/5728919a96f1c6f21e612b50ae1b6e66ecc1baff))
- **desktop:** Hover actions, right-click menus and safe rows for the mouse ([a59ac3f](https://github.com/WorkWithAfridi/ARIA/commit/a59ac3ff7eca4a601a518ac8226979c3288a116f))
- **desktop:** Explore with the wheel, keys, chevrons and an up-next list ([45aa61c](https://github.com/WorkWithAfridi/ARIA/commit/45aa61cd1273098b025922117f2e447e1f423b2e))
- **desktop:** Sheets become dialogs for a mouse ([6c4a645](https://github.com/WorkWithAfridi/ARIA/commit/6c4a645ef5bee6376e43d13b250b245f55bf46c0))
- **desktop:** Player scrub hover, wheel and keys, two columns, Esc, focus feedback ([3f13609](https://github.com/WorkWithAfridi/ARIA/commit/3f1360912cdde49508b1250c89f96c1d54877a24))
- **desktop:** Two-pane Settings, song tables and keyboard compare ([5f707e4](https://github.com/WorkWithAfridi/ARIA/commit/5f707e48768955077833274dfccbf90b82161d52))
- **desktop:** Complete Windows mouse and keyboard interactions ([30dcb3c](https://github.com/WorkWithAfridi/ARIA/commit/30dcb3c0f1334f2961bfba7f7b73ad7f2fddc6b2))
- **desktop:** Settings and Equalizer on the navigation rail ([16c53de](https://github.com/WorkWithAfridi/ARIA/commit/16c53debd5be845f661151dc6fe1e09ac8a51a3b))
- **desktop:** Shelves and chip rows become wrapping grids on wide windows ([3d6f510](https://github.com/WorkWithAfridi/ARIA/commit/3d6f5101f5ad889e051962afc0294caea21dea5b))
- **desktop:** Spotify-style Now playing panel beside the page ([e39029b](https://github.com/WorkWithAfridi/ARIA/commit/e39029bcc6817eb216840e17c9074a9eb6588700))
- **desktop:** One Now playing side menu with lyrics, queue and credits ([6e9d93b](https://github.com/WorkWithAfridi/ARIA/commit/6e9d93b79b2b19f1b0407919af3349a965da61df))
- **audio:** Shared EQ pipeline model, true response and audio feature flags ([37c811f](https://github.com/WorkWithAfridi/ARIA/commit/37c811f29d43145a47bed3f2dffa43133718dea1))
- **audio:** Stillwave DSP in the Media3 sink behind dspEngine ([173bbdf](https://github.com/WorkWithAfridi/ARIA/commit/173bbdf9007868e9ba7b13a27ccdeebb8f52d541))
- **eq:** Parametric, 15/31-band, tone, stereo and correction state ([66bb3fd](https://github.com/WorkWithAfridi/ARIA/commit/66bb3fdc633cbf8f7b71722ee004ece1df29a797))
- **desktop:** AfChain v2 renders the parametric pipeline for libmpv ([0b6f2ba](https://github.com/WorkWithAfridi/ARIA/commit/0b6f2ba3154a6b5464247ed399b11473bf5ec83c))
- **eq:** AutoEQ headphone correction search and profiles ([9fd55e1](https://github.com/WorkWithAfridi/ARIA/commit/9fd55e13862ee78ea1377835d3a7d63137bf81f1))
- **eq:** Parametric editor, true response curve, tone and headphone correction UI ([0d7194c](https://github.com/WorkWithAfridi/ARIA/commit/0d7194c487d83038f90ed2d91889cad664e03053))
- **audio:** Auto, High and Data saver streaming quality with Opus preference ([bda09ab](https://github.com/WorkWithAfridi/ARIA/commit/bda09ab5b54b1f1437c67a1269fa951211f1b634))
- **downloads:** Original format without re-encoding, MP3 at 320 kbps ([a812335](https://github.com/WorkWithAfridi/ARIA/commit/a812335d9ba92942e8dc5963fddfbf1d0b1eb88c))
- **audio:** Stream info readout on the equalizer page ([8ca8ea0](https://github.com/WorkWithAfridi/ARIA/commit/8ca8ea0f5b435276b904b86b4c4521dcbc20b4a6))
- **desktop:** Exclusive audio output setting ([de51c1b](https://github.com/WorkWithAfridi/ARIA/commit/de51c1b111a1cec3f1db8487dba9dbabba18b78c))
- **audio:** Enable verified audio features in release builds ([ae2d435](https://github.com/WorkWithAfridi/ARIA/commit/ae2d435da97b880134d8d91b6bdf78dee9a594d2))

### Bug fixes

- **player:** Announce scrub values for the progress slider and clean analyzer baseline ([a0c006c](https://github.com/WorkWithAfridi/ARIA/commit/a0c006caff637f6ecb0dfb32a039fc834455cf55))
- **windows:** Serve streams through a loopback server in bounded ranges ([8e5ad6b](https://github.com/WorkWithAfridi/ARIA/commit/8e5ad6bc87a8dd7d5f0ceb6c33246f69e582760c))
- **desktop:** Grids show whole rows so no lone item sits on the last row ([f97bbf2](https://github.com/WorkWithAfridi/ARIA/commit/f97bbf252d3cd3c0814abdcfd945f2d8763809e1))
- **desktop:** The dock heart follows like toggles ([55c9206](https://github.com/WorkWithAfridi/ARIA/commit/55c9206556de55281b56492898443758c49eb7dc))
- **desktop:** Backdrop cover runs the full height instead of cutting off halfway ([b476c8c](https://github.com/WorkWithAfridi/ARIA/commit/b476c8c627d43671c846a752cbb9999bb403c1d5))
- **audio:** DSP stereo controls follow EQ bypass and Compare ([ea3964e](https://github.com/WorkWithAfridi/ARIA/commit/ea3964e10e73e35cb4df9a9a1c50b5096dfffa2f))
- **eq:** Level-matched hold to compare ([2eabdb7](https://github.com/WorkWithAfridi/ARIA/commit/2eabdb75e4512abffa67d1210ef4afa16bfc56bd))
- **audio:** No mpv volume boost above 100% without a limiter ([166fa03](https://github.com/WorkWithAfridi/ARIA/commit/166fa03dd3e91ed964e48aff30dd899aa58f9b78))
- **dsp:** Smooth limiter attack and slower release ([930b7e8](https://github.com/WorkWithAfridi/ARIA/commit/930b7e8f2472ace4f3d65c1c7d34b08d9a30e7a4))
- **desktop:** Plain shortcuts no longer fire while typing in a text field ([063b730](https://github.com/WorkWithAfridi/ARIA/commit/063b73093aa422c5564c58ce1c4db75f6ef2dcb2))
- **ci:** Track the Gradle wrapper for clean builds ([76068b0](https://github.com/WorkWithAfridi/ARIA/commit/76068b03471c2479e61745e75724e48af03c549b))
- **ci:** Stage release assets outside the checkout ([d9469c8](https://github.com/WorkWithAfridi/ARIA/commit/d9469c80096c0ad6a42db6983082b5681c8dca82))

### Design

- **desktop:** Trim the dock to like, queue, output and volume ([ea6a5a5](https://github.com/WorkWithAfridi/ARIA/commit/ea6a5a52b19ff5d3a6918a858184e57c1c1f4141))
- **desktop:** Child screen title bar sits in the middle column ([121c7eb](https://github.com/WorkWithAfridi/ARIA/commit/121c7eb607cd7ae4e4b4e84918c57749de5abf81))
- **player:** Centre the full screen player vertically on wide windows ([bdee207](https://github.com/WorkWithAfridi/ARIA/commit/bdee20720dfbea995eeb57fd6fd361b7152fb9db))

### Refactoring

- **android:** Move provider logic into a shared Kotlin core ([229fa64](https://github.com/WorkWithAfridi/ARIA/commit/229fa64046bb791525d0185b533ead189bf10ab6))
- **audio:** Remove loudness normalization ([d30cddd](https://github.com/WorkWithAfridi/ARIA/commit/d30cddd5a2c91ce187804779e430b432a278dab3))

### Documentation

- **windows:** Research and phased plan for Windows parity ([c59f8d8](https://github.com/WorkWithAfridi/ARIA/commit/c59f8d8212bc81986735db993614b3cc8ddb4004))
- **platform:** Document the feature flag rules and record Windows D0/D1 status ([9c860de](https://github.com/WorkWithAfridi/ARIA/commit/9c860de7be8fc19bfa13ffd87d68e6f36f2ee79f))
- **windows:** Full plan with desktop layout, flag rollout, build/CI and task breakdown ([ae414cf](https://github.com/WorkWithAfridi/ARIA/commit/ae414cf593bad5c2e21cc23c787149f5dbcb97c3))
- **windows:** Update status to what is built and what remains ([0fd883e](https://github.com/WorkWithAfridi/ARIA/commit/0fd883e5b47192a97c44d6562a5fc2ea8410034d))
- **windows:** Release candidate status, Windows release steps and rollout ([8f89127](https://github.com/WorkWithAfridi/ARIA/commit/8f89127232c7890a4c447b138fa36a47aaefef16))
- **desktop:** Plan for adapting touch and gesture UI to mouse and keyboard ([a714bc3](https://github.com/WorkWithAfridi/ARIA/commit/a714bc3c2777b98f352015ac650e1fd49f358e49))
- **release:** Describe automatic releases ([da6dd4c](https://github.com/WorkWithAfridi/ARIA/commit/da6dd4c13fbb85f246a0c4a2e65b256494a2dccb))
- **readme:** Give the README a banner, feature cards and a friendlier voice ([7793ca9](https://github.com/WorkWithAfridi/ARIA/commit/7793ca9857882e9e854b36b77da35ad96f223d16))
- **readme:** Drop the duplicate screenshots section ([3fdcb0b](https://github.com/WorkWithAfridi/ARIA/commit/3fdcb0ba04a6df71f8bcffde8a93a0a0ceb87100))
- **audio:** Research and plan for audio quality and a parametric equalizer ([13206fc](https://github.com/WorkWithAfridi/ARIA/commit/13206fc2be9d51e142d84164083b0fd81d550f85))
- **audio:** Record what landed, findings and remaining work ([cf78325](https://github.com/WorkWithAfridi/ARIA/commit/cf783250e4ba906b00b4fc4abbef4359dcdf0b36))
- **readme:** Showcase the Windows build ([6fd91da](https://github.com/WorkWithAfridi/ARIA/commit/6fd91da138a5d89c76290b37e36e73684cdeba6d))

### Build and CI

- **windows:** Release script staging a jlink core runtime and ffmpeg ([7316f26](https://github.com/WorkWithAfridi/ARIA/commit/7316f26c79cf2c4efc0335f55cdcabf9747a11f6))
- **windows:** Analyze, desktop tests, core build and release build ([aa3323f](https://github.com/WorkWithAfridi/ARIA/commit/aa3323f640f957b87f31b1c8bd46152b2fffb475))
- **windows:** Inno Setup installer, portable zip and optional signing ([690f6bf](https://github.com/WorkWithAfridi/ARIA/commit/690f6bfe50b20b535ae6d1bd1c8b449e9b08e068))
- **release:** Release automatically on every push to main ([fe7737c](https://github.com/WorkWithAfridi/ARIA/commit/fe7737ca7814b425e392626b35faa06bb32bfb45))
- **release:** Publish Windows installer and portable ZIP ([a30579e](https://github.com/WorkWithAfridi/ARIA/commit/a30579e94eabc28dc99dd42c3857b857399204fd))

### Dependencies

- **deps:** Bump flutter_bloc from 9.1.3 to 9.1.4 ([fc974d2](https://github.com/WorkWithAfridi/ARIA/commit/fc974d2aae43be9454805d8c5d9947943f86b3fe))

### Maintenance

- **ci:** Bump actions/checkout from 4 to 7 ([835faa2](https://github.com/WorkWithAfridi/ARIA/commit/835faa256ef51ec4a92f45f8e3b82877e812bc95))

## [1.0.0] - 2026-12-21

### Features

- Establish Stillwave with immutable feature Cubits ([0b9a156](https://github.com/WorkWithAfridi/ARIA/commit/0b9a15645783ed0188309253fcf788fcd660dfbd))
- Add accessible app motion and animated intro flow ([c6040af](https://github.com/WorkWithAfridi/ARIA/commit/c6040af6224881d1b532ed9970e2ce5bee0aa740))
- Integrate YouTube streaming and personalized home ([5dca440](https://github.com/WorkWithAfridi/ARIA/commit/5dca440c5b57390c7df7d674b83865a220900532))
- Populate home with YouTube Music discovery shelves ([603957a](https://github.com/WorkWithAfridi/ARIA/commit/603957a60a2c91d95fe8cfcc0d0116ed93de1ee3))
- Expand discovery and personalized music flows ([4e1b43b](https://github.com/WorkWithAfridi/ARIA/commit/4e1b43bfbb7644e4f2c886e1dd359f73c0e25eb4))
- Add native SABR streaming playback ([9273e95](https://github.com/WorkWithAfridi/ARIA/commit/9273e95e807a3059b838d75f91d4bf201d781af4))
- Adapt expressive theme to current track ([399b22a](https://github.com/WorkWithAfridi/ARIA/commit/399b22a0cccb8322896739c6df263a3fa0004620))
- Redesign player with cover and lyrics modes ([73563c2](https://github.com/WorkWithAfridi/ARIA/commit/73563c2e7747c97e48277b002138daa8143d7795))
- Restore last track and playback queue ([d154e63](https://github.com/WorkWithAfridi/ARIA/commit/d154e636845186233165e6c1ec0634e45d614328))
- **playback:** Add background media controls and expanded equalizer ([a7a1b89](https://github.com/WorkWithAfridi/ARIA/commit/a7a1b89cada0f6dde73119b3f9144aafaa495b69))
- **discovery:** Personalize onboarding and add paginated music browsing ([3c67594](https://github.com/WorkWithAfridi/ARIA/commit/3c6759428179214287fcdd37ee16c24e175432cf))
- **ui:** Unify flat surfaces and restore glass playback dock ([e09c310](https://github.com/WorkWithAfridi/ARIA/commit/e09c3101eb7a9259b4a49982a79289280b144bcd))
- **ui:** Show saved track backdrop on startup splash ([ecfe155](https://github.com/WorkWithAfridi/ARIA/commit/ecfe155236089f25e84d346a027029a5e87c1564))
- **library:** Restore saved collections and actions ([cbc5dec](https://github.com/WorkWithAfridi/ARIA/commit/cbc5deca308fdf25e2f25a7448796b8857e20372))
- **home:** Compact the personalized mix card ([8377246](https://github.com/WorkWithAfridi/ARIA/commit/8377246b55e46a8e3255809e9be2d77a8a9d35a2))
- **downloads:** Save public audio files and enable offline playback ([323a961](https://github.com/WorkWithAfridi/ARIA/commit/323a961739ddfbb93251bac07143bc858dcc6627))
- **library:** Add a Downloads folder shortcut ([43b0238](https://github.com/WorkWithAfridi/ARIA/commit/43b0238b66318238caaa82418d10cd47732273dd))
- **player:** Show live download status in player menu ([0b56863](https://github.com/WorkWithAfridi/ARIA/commit/0b568631b6d3790f2d6f3087255fe4816e808db0))
- **player:** Open album when tapping track artwork ([b144403](https://github.com/WorkWithAfridi/ARIA/commit/b144403d880ccbd8f46f99d6b3bb1026325c5350))
- **player:** Enlarge mini player and add swipe gestures ([b3b1526](https://github.com/WorkWithAfridi/ARIA/commit/b3b15265c5f53140e302fb1efb49e86fc4a14e3d))
- **motion:** Animate navigation and collection browsing ([1f471bf](https://github.com/WorkWithAfridi/ARIA/commit/1f471bf4350dec056aaa35a42acdfc02b94c61e4))
- **player:** Animate playback and fix lyric scrolling ([aa50a58](https://github.com/WorkWithAfridi/ARIA/commit/aa50a5808dd1b18debcb7e2e413e06911884a7ca))
- **player:** Add themed waveform scrubber ([2a7aee7](https://github.com/WorkWithAfridi/ARIA/commit/2a7aee7d9b7c7bf5ebf0510054fb7589b0b9fff5))
- **audio:** Expose live playback waveform samples ([0e3f37b](https://github.com/WorkWithAfridi/ARIA/commit/0e3f37b3e6d4ed2d6162e350ff9d98b2fd51c553))
- **player:** Render live playback waveform scrubber ([c9bb0fe](https://github.com/WorkWithAfridi/ARIA/commit/c9bb0fe8f6dbd400fd2f7e4434f540bae47117b2))
- **player:** Move mini player into record nav tab ([66b0ecb](https://github.com/WorkWithAfridi/ARIA/commit/66b0ecb3d9602fbaa2b4e4831c60056a8b5650f1))
- **home:** Rank from decayed listening signals, skips and hides ([5e3e4e5](https://github.com/WorkWithAfridi/ARIA/commit/5e3e4e54854686676d9c60f36b6264a19daad315))
- **home:** Add provider chips, related pages and charts ([4d86fd3](https://github.com/WorkWithAfridi/ARIA/commit/4d86fd33e7033d9f18b91b6888aed64c26cac181))
- **home:** Match chip shelves to the listener's taste ([181c8bf](https://github.com/WorkWithAfridi/ARIA/commit/181c8bf104973cc4aa8a8e384b23bc5256cef036))
- **search:** Library matches, personal empty state and recently opened ([8f37e34](https://github.com/WorkWithAfridi/ARIA/commit/8f37e34920bf47b546f58440b8b7b28f98411cd0))
- **library:** Sorting, smart collections, richer playlists, backup and follow ([f77ddde](https://github.com/WorkWithAfridi/ARIA/commit/f77dddecb57a399f2dba1eaaba5ae4b9e2d64c40))
- **search:** Structured All results, top result and mood browsing ([da35d3a](https://github.com/WorkWithAfridi/ARIA/commit/da35d3adcdc084bce0b9ae97fc0f843b69f97838))
- **queue:** Endless autoplay queue with real shuffle, history and repeat modes ([b5419e7](https://github.com/WorkWithAfridi/ARIA/commit/b5419e7df5ce90308308b914b298280c49c77591))
- **audio:** Pre-resolve the next song and play it gaplessly ([f0d0360](https://github.com/WorkWithAfridi/ARIA/commit/f0d03603f06c3c298755b1d3e3cd3c28414a9978))
- **audio:** Loudness normalization, 10-band EQ with a limiter and mono ([df4b771](https://github.com/WorkWithAfridi/ARIA/commit/df4b77194e0b5006b17e477fcf831f7b2fab833b))
- **queue:** Explain autoplay songs that come from a liked song ([da66fc2](https://github.com/WorkWithAfridi/ARIA/commit/da66fc242fe5830a116d140e82bfe4d75bc9dc3c))
- **widgets:** Sync a widget snapshot and run widget taps in the session ([5465c52](https://github.com/WorkWithAfridi/ARIA/commit/5465c520f764202c80887e9170174a6b943ea61d))
- **widgets:** Now Playing and Start listening Android widgets ([9009b40](https://github.com/WorkWithAfridi/ARIA/commit/9009b4086c0a429042d764510b9f9eaf9d4c7efa))
- **settings:** Add a Home screen widgets page that pins the widgets ([78d4127](https://github.com/WorkWithAfridi/ARIA/commit/78d41276c43a6a51daf53dbf03efdd30ea11f794))
- **explore:** Preview player pool and Most replayed hook lookup ([49697f7](https://github.com/WorkWithAfridi/ARIA/commit/49697f764d676e3ad077f3d98e56f72be03647dd))
- **explore:** On-device ranking engine and feed view model ([910f1ee](https://github.com/WorkWithAfridi/ARIA/commit/910f1ee8495c2613a0f84b62c8918a44a60b2afc))
- **nav:** Home, Search, Player, Library and Explore bar with the Explore feed ([ef8d281](https://github.com/WorkWithAfridi/ARIA/commit/ef8d28188a6478c9f43488c32d0699bd545d9239))
- **settings:** Backup files, Hidden music and widget pin feedback ([9294560](https://github.com/WorkWithAfridi/ARIA/commit/929456008d817ebf6a08483db9babb9ac028819f))
- **explore:** Build every source from your own listening ([af2e711](https://github.com/WorkWithAfridi/ARIA/commit/af2e711bbf005a13c390ebb116534c157ec45f8a))
- **permissions:** Add a notification permission channel for Android 13+ ([8b01f78](https://github.com/WorkWithAfridi/ARIA/commit/8b01f787e79024fecadf9af527a6cd41855b003e))
- **onboarding:** New intro with tour, artist taste picker, setup and What's new ([7b73e64](https://github.com/WorkWithAfridi/ARIA/commit/7b73e646694b338bc873f0ca42079dabe5a4a4ed))

### Bug fixes

- Make home discovery more global ([4766f0b](https://github.com/WorkWithAfridi/ARIA/commit/4766f0b4327c4f7bfbc795c6c9dabf415da442e0))
- Filter regional shelves from restored home ([00efa93](https://github.com/WorkWithAfridi/ARIA/commit/00efa93cc7846d78c20201fcd9f4e76dc65e400f))
- Smooth track backdrop and mini player overlays ([566b4cf](https://github.com/WorkWithAfridi/ARIA/commit/566b4cfa1c45e778c996c95ec977f4999fbc0a85))
- Match lyrics backdrop to shared track treatment ([bf6d2f0](https://github.com/WorkWithAfridi/ARIA/commit/bf6d2f024b590fe33db2135ed60d6aaad9197f9a))
- Extend lyrics backdrop behind playback dock ([e848cbd](https://github.com/WorkWithAfridi/ARIA/commit/e848cbddcf3710dcd75782c4f610df0f58102841))
- **ui:** Reuse small artwork for track backdrop ([c215b66](https://github.com/WorkWithAfridi/ARIA/commit/c215b66355bfd4c1f0f3ea81c769793c51996013))
- **ui:** Show full synced lyric lines ([a80e235](https://github.com/WorkWithAfridi/ARIA/commit/a80e23582a20ea94bfdeba60a0b03606e79f71fb))
- **ui:** Hide mix track count summary ([78271ab](https://github.com/WorkWithAfridi/ARIA/commit/78271aba02097e5d4166a95f698d14291ce289b2))
- **metadata:** Replace play counts with collection artist ([b8bbc14](https://github.com/WorkWithAfridi/ARIA/commit/b8bbc14155b5bf5e4eded154f9837c36c152d642))
- **playback:** Restore cold-start playback and save tagged MP3 downloads ([cdf6ae7](https://github.com/WorkWithAfridi/ARIA/commit/cdf6ae76fa7477758da9e76fa9a7e12af2cb7174))
- **lyrics:** Preserve synced lyric position ([e56b85d](https://github.com/WorkWithAfridi/ARIA/commit/e56b85d5ec9dfd696a967a8acfbb36efc0516247))
- **navigation:** Use settings gear icon ([1680314](https://github.com/WorkWithAfridi/ARIA/commit/1680314c5d92dffee5de2473169a285110dc6e10))
- **layout:** Prevent mini player overlapping navigation ([8fac3c7](https://github.com/WorkWithAfridi/ARIA/commit/8fac3c7f86f5e11158ca902542dbb6f9c41c5e40))
- **player:** Improve artist navigation and lyric timing ([088b257](https://github.com/WorkWithAfridi/ARIA/commit/088b257897c183f2453d040457538b62bcddd911))
- **motion:** Remove directional home entrances ([1321458](https://github.com/WorkWithAfridi/ARIA/commit/1321458766cf9b421c39eda82052bec3e1791830))
- **home:** Disable motion in scrolling content ([78e98d1](https://github.com/WorkWithAfridi/ARIA/commit/78e98d132617477e480326fe39aecaf2a410e2c4))
- **library:** Give flat track rows more room ([9eb6ff5](https://github.com/WorkWithAfridi/ARIA/commit/9eb6ff581559c975a964278eec1c9e8ad705eaec))
- **ui:** Preserve square track artwork and round play buttons ([e6cf832](https://github.com/WorkWithAfridi/ARIA/commit/e6cf832685c6255151ed117b3ce69cafcfe10451))
- **home:** Sample quick pick cover colors ([f2578f4](https://github.com/WorkWithAfridi/ARIA/commit/f2578f482f28803a1e542f4dc0c752a49e72ef46))
- **home:** Sample curated card cover colors ([4d73282](https://github.com/WorkWithAfridi/ARIA/commit/4d73282d391fc53b85f89991136e7d8afc6f5c21))
- **ui:** Theme system navigation area across screens ([2c36802](https://github.com/WorkWithAfridi/ARIA/commit/2c36802dd06530731412e375e08b6c51e8bd476b))
- **nav:** Align active marker across five items ([0a95995](https://github.com/WorkWithAfridi/ARIA/commit/0a959954451163e18c5e822f489b6eb9906d86fd))
- **player:** Make the player options sheet scrollable ([7e479cd](https://github.com/WorkWithAfridi/ARIA/commit/7e479cd3c74b0b61526642230777473d7fa965c7))
- **android:** Center the adaptive launcher icon ([a00833e](https://github.com/WorkWithAfridi/ARIA/commit/a00833ec630fa12ec6df91ea94d288d804f5dfcf))
- **test:** Make flutter analyze clean so CI can gate on it ([12f1edb](https://github.com/WorkWithAfridi/ARIA/commit/12f1edb36fccfc66eab8b07a62d3c821b4c62948))

### Design

- Compact layouts and improve responsive content density ([302007b](https://github.com/WorkWithAfridi/ARIA/commit/302007b221f658a70bf215527f1dd8af567ab074))
- Refine app headers and playback surfaces ([dd50075](https://github.com/WorkWithAfridi/ARIA/commit/dd50075f86f3b91c678ea913182dc0ee2911aaca))
- Default to dark expressive theme ([8ef7d52](https://github.com/WorkWithAfridi/ARIA/commit/8ef7d52391c4ffb6d7c7014a68d4b676075e71ff))
- Fix lyrics layout spacing ([b0cafbd](https://github.com/WorkWithAfridi/ARIA/commit/b0cafbd8ea97d331e2807ee9443700782a14c0d3))
- Make quick picks a horizontal three-row shelf ([3a9543e](https://github.com/WorkWithAfridi/ARIA/commit/3a9543e013a27d7207d257ba3a1fc5aa5fa981d0))
- Compact player artwork with lyric preview ([02cb2d1](https://github.com/WorkWithAfridi/ARIA/commit/02cb2d18b6ff7b114823db3bd76b15c293d1987f))
- Refine lyric-aware player layouts ([742b27f](https://github.com/WorkWithAfridi/ARIA/commit/742b27f3abc67f33833c52bc8e553bf98b67c182))
- Float translucent mini player over content ([eff8696](https://github.com/WorkWithAfridi/ARIA/commit/eff8696387161972b5021fa2e38c72091fde64ae))
- Left align compact lyric preview ([5776448](https://github.com/WorkWithAfridi/ARIA/commit/5776448e7f76ed741b70aefd5c7d26babd7c197f))
- Add current track backdrop across pages ([01f4dff](https://github.com/WorkWithAfridi/ARIA/commit/01f4dfff6d2ceb3eb372f1448eba0fdc58249f25))
- Stabilize lyrics space and show full queue ([a6fd872](https://github.com/WorkWithAfridi/ARIA/commit/a6fd872054fcd3c6ead0056083030ada73c7baa1))
- Extend translucent track backdrop behind system bars ([77af529](https://github.com/WorkWithAfridi/ARIA/commit/77af52904a42d5f93cad2b8a8cb19783a4a05bec))
- Keep translucent cover behind lyrics ([9c05290](https://github.com/WorkWithAfridi/ARIA/commit/9c0529074381418f1826d54c5c738d0c071578b1))
- **appbar:** Remove icon from app name ([f87aa3d](https://github.com/WorkWithAfridi/ARIA/commit/f87aa3d0f3be2fd2cfdf0ce0ec6e725dfcadcc06))
- **player:** Refresh now playing layout ([01f8415](https://github.com/WorkWithAfridi/ARIA/commit/01f8415d93117cd7c2656fe8591f388afb85a0ff))
- **player:** Center artist label ([d3bf806](https://github.com/WorkWithAfridi/ARIA/commit/d3bf8068b1c6e81d92485ff414329e1146a8ca90))
- **player:** Show upcoming queue below controls ([82b5e3a](https://github.com/WorkWithAfridi/ARIA/commit/82b5e3a1eb55b823ed611a53ead42cef077a0da7))
- **library:** Unify flat rows and cover corners ([6aa181a](https://github.com/WorkWithAfridi/ARIA/commit/6aa181a028138d1191a2b986b4360facb4ff8bcd))
- **collection:** Remove header play and shuffle buttons ([9964757](https://github.com/WorkWithAfridi/ARIA/commit/99647578f43ea75a59d27687c072c7cd5c184815))
- **collection:** Style save action and align download ([8c37ae2](https://github.com/WorkWithAfridi/ARIA/commit/8c37ae2d0e890a1bfa21ccde08ebb1ce73ce9882))
- **collection:** Show saved library state in button ([892be2b](https://github.com/WorkWithAfridi/ARIA/commit/892be2b61254626d723fa4feaec2084757cfcb17))
- **home:** Add personalized playlist carousel ([1606702](https://github.com/WorkWithAfridi/ARIA/commit/16067022ef28de6666ec724282865fe0f6551f5d))
- **home:** Make curated playlist cards clickable ([ac9878f](https://github.com/WorkWithAfridi/ARIA/commit/ac9878f2638e1d7e8a9b497fd3596befd2fa44f0))
- **home:** Fade playlist covers into card panels ([c52adf0](https://github.com/WorkWithAfridi/ARIA/commit/c52adf0af347198fcda937851d4bd501796ac254))
- **home:** Reduce curated card height ([bd1d658](https://github.com/WorkWithAfridi/ARIA/commit/bd1d6588dae3e701e9bcee7fb750bd924f447b84))
- **home:** Color quick picks and reorder section ([29648ba](https://github.com/WorkWithAfridi/ARIA/commit/29648ba29aea2cd27c99eea5e9f4bebb0a62af4b))
- **home:** Trial Manrope and Phosphor styles ([6a7bc80](https://github.com/WorkWithAfridi/ARIA/commit/6a7bc802563fba2891e731f19788ee3b742182d0))
- **nav:** Limit icon trial to bottom bar ([69e096d](https://github.com/WorkWithAfridi/ARIA/commit/69e096db86808ae1aeb4f5d7191efb7381b8a03b))
- **icons:** Use Phosphor glyphs across components ([5e72b49](https://github.com/WorkWithAfridi/ARIA/commit/5e72b49f83022c4d440213b4baa98727248ab379))
- **typography:** Apply Manrope throughout app ([45ad308](https://github.com/WorkWithAfridi/ARIA/commit/45ad308704fa0ad77ad5f0772b0ff16d10dfd8bb))
- **buttons:** Remove tap shadows across app ([bf96530](https://github.com/WorkWithAfridi/ARIA/commit/bf965304839b52caaa4f4c3e5d333e41358be2bc))
- **nav:** Hide bottom bar labels ([daff179](https://github.com/WorkWithAfridi/ARIA/commit/daff179072d6deb4b8b80e751282f61980794208))
- **branding:** Remove marks from splash and mini player ([bb1c0d5](https://github.com/WorkWithAfridi/ARIA/commit/bb1c0d5a5c51fd012fcfc216c7c641b6e6b5ba8e))
- **player:** Enlarge record cover ([66fc638](https://github.com/WorkWithAfridi/ARIA/commit/66fc63816b1b58c6a94c9e1dc65ecf7f4e39c595))
- **player:** Use down caret to close player ([89cc5e3](https://github.com/WorkWithAfridi/ARIA/commit/89cc5e38c43e2252302cdc5bf7332173355f7519))
- **player:** Increase record center cover ([acb6649](https://github.com/WorkWithAfridi/ARIA/commit/acb664933048120b63efed2c48b184d115e8c756))
- **branding:** Use Allura for Stillwave wordmark ([8cb8f50](https://github.com/WorkWithAfridi/ARIA/commit/8cb8f50cb730d2b27fd5643d5f23ff1ccaab9904))
- **branding:** Switch wordmark to Space Grotesk ([c6354b1](https://github.com/WorkWithAfridi/ARIA/commit/c6354b14208373b3bdedad01778e409960f87926))
- **collections:** Vary artwork frames by material shape ([1466cbf](https://github.com/WorkWithAfridi/ARIA/commit/1466cbf2851530c062cac9c270cbfdb3ab1a45ae))
- **navigation:** Slide between main tabs ([078481e](https://github.com/WorkWithAfridi/ARIA/commit/078481e72b2e951ea4b7aac5670c23c2f35e5cf5))
- **player:** Expand and animate lyric preview ([842edf5](https://github.com/WorkWithAfridi/ARIA/commit/842edf5a8a9dd1e4390c04b4c26e334e971115f2))
- **player:** Queue sections, playing from, compact up next and sleep timer ([faa42e0](https://github.com/WorkWithAfridi/ARIA/commit/faa42e00b4afd8d0a9a42699ba46f85b16acff79))
- **eq:** Response curve, preset chips, hold to compare and sound settings ([ca3bc02](https://github.com/WorkWithAfridi/ARIA/commit/ca3bc0204277d72792e122b68fdd8fbdd7f8c055))
- **player:** Remove the playing-from label and fill the liked heart ([ee3147b](https://github.com/WorkWithAfridi/ARIA/commit/ee3147b9f28dc12740d839f1bc7aa6b53b227db0))
- **nav:** Keep the Settings gear on Library only, wordmark everywhere else ([1e883c1](https://github.com/WorkWithAfridi/ARIA/commit/1e883c18d64d32114541acc0103d496c35128d5f))
- **explore:** Draw the artwork backdrop under the status bar and add the wordmark ([e0a8802](https://github.com/WorkWithAfridi/ARIA/commit/e0a880229177e3eae09ab909ced2cec27816d1cc))
- **explore:** Drop the wordmark from Explore and use a sparkle tab icon ([62d6b6f](https://github.com/WorkWithAfridi/ARIA/commit/62d6b6f9d3a5a10eb009942f106d40b1b528f3e5))
- **settings:** Flatten Backup and Widgets pages and share the restore preview ([ee299d6](https://github.com/WorkWithAfridi/ARIA/commit/ee299d6748adeb2b6f81301cd19b7b2f4a7b60a8))
- **brand:** Remove YouTube, Metrolist and LRCLIB mentions from user-facing text ([9e6c1a7](https://github.com/WorkWithAfridi/ARIA/commit/9e6c1a75db740c03b02488d531901379e3089825))

### Refactoring

- Organize feature Cubits and remove obsolete design sources ([ba1e872](https://github.com/WorkWithAfridi/ARIA/commit/ba1e872ea0c2977e0e6ef9e04192873692691133))
- Organize app into architecture layers ([a6995d1](https://github.com/WorkWithAfridi/ARIA/commit/a6995d1ea8455d73a7e39567d44b7765aee74ab6))
- **catalog:** Rename the provider bridge and move token helpers into the app package ([54adbc8](https://github.com/WorkWithAfridi/ARIA/commit/54adbc8a9f9a5170da9d9caf3d06f8e5d8989c70))
- **arch:** Keep domain free of data-layer calls and document layer rules ([86c46f6](https://github.com/WorkWithAfridi/ARIA/commit/86c46f642a535662888c4fbb9531c4e7a872a399))

### Documentation

- Add AI agent guidance and specialist profiles ([1203a37](https://github.com/WorkWithAfridi/ARIA/commit/1203a372a7baaab186e83b4d7c02b34951d64b1a))
- Describe personalized browsing and Android background playback ([33c613e](https://github.com/WorkWithAfridi/ARIA/commit/33c613e69a74cbdccc06184d56e7e8ddb8d6a788))
- **agents:** Add CLAUDE.md quick context ([23d49c4](https://github.com/WorkWithAfridi/ARIA/commit/23d49c4e4b5163f41369329dff9e7f98a02fe38f))
- **home:** Add recommendations research and improvement plan ([e0fc2cd](https://github.com/WorkWithAfridi/ARIA/commit/e0fc2cd4f527f025985dc6de3b41030722eecccd))
- **home:** Record implemented phases 1 and 2 ([fc491c6](https://github.com/WorkWithAfridi/ARIA/commit/fc491c619518f65a42cb197f81079f773166d8c6))
- **home:** Record provider recommendations (phase 3) ([12822b4](https://github.com/WorkWithAfridi/ARIA/commit/12822b48cd23ff7f1aab125cef945483ca13736d))
- **search:** Add search and library research and improvement plan ([5a4eced](https://github.com/WorkWithAfridi/ARIA/commit/5a4eced64ceda333c56e0123475d33aa2fac5be8))
- **design:** Add design system and align the equalizer reset button ([bab2766](https://github.com/WorkWithAfridi/ARIA/commit/bab2766181a09f7e1f55b3361adf786f70c08d70))
- **player:** Add player, queue and equalizer audit and plan ([63e157f](https://github.com/WorkWithAfridi/ARIA/commit/63e157f8c2633e203c8cb99fd32ea365002d5490))
- **player:** Document gapless, loudness, the 10-band EQ and queue state ([3a781d4](https://github.com/WorkWithAfridi/ARIA/commit/3a781d47d7f90d87640c7f7fbf6b70db64fc5b86))
- **widgets:** Research and phased plan for Android home screen widgets ([86c28eb](https://github.com/WorkWithAfridi/ARIA/commit/86c28eb913917bb982e27675b917ee780fbb7945))
- **widgets:** Record the RemoteViews decision and the as-built design ([415039e](https://github.com/WorkWithAfridi/ARIA/commit/415039e02afd06ddfaf46479adeba153c4a10da6))
- **explore:** Plan the Explore feed, the new navigation and settings page fixes ([e448968](https://github.com/WorkWithAfridi/ARIA/commit/e4489682ab04e8dc512b121606a089d19a80a552))
- **explore:** Record what was built for Explore, navigation and settings ([4383cc7](https://github.com/WorkWithAfridi/ARIA/commit/4383cc72426f6e5f7ca69efabb55999f01cb241a))
- **onboarding:** Plan the new intro, taste picker, setup and What's new ([8d35771](https://github.com/WorkWithAfridi/ARIA/commit/8d35771959d4fdaa675d67c7770805f97cfc41b2))
- **onboarding:** Record the as-built onboarding and permissions channel ([26be70a](https://github.com/WorkWithAfridi/ARIA/commit/26be70aa16a323a2ad128e10f982bc489448f8ee))
- Describe the catalog bridge and layers without upstream app names ([725278f](https://github.com/WorkWithAfridi/ARIA/commit/725278f6dd5e3191a1e01ef4f96ccfa48cd64ee0))
- **readme:** Rewrite the README for open source with screenshots ([bae55a8](https://github.com/WorkWithAfridi/ARIA/commit/bae55a8c0e605ef54f038783a2ef1262c9335dba))
- **release:** Document CI, the release flow and signing secrets ([1066a9c](https://github.com/WorkWithAfridi/ARIA/commit/1066a9c9c00d4074b804d6f6b2c20c16db6a5879))

### Tests

- **player:** Assert artwork opens without hero motion ([b600961](https://github.com/WorkWithAfridi/ARIA/commit/b600961f726ec354a717a835431f13b4bc4f1bf9))

### Build and CI

- Analyze, test and build an APK on every push to main ([75fe858](https://github.com/WorkWithAfridi/ARIA/commit/75fe8588db701c051bfe9b60654180b16cec1324))
- **release:** Publish tagged releases with signed builds and generated notes ([be6822b](https://github.com/WorkWithAfridi/ARIA/commit/be6822b668491074a5beaa4af5a52c6712bd21fc))

### Maintenance

- Refresh Stillwave app icon assets ([0015c1d](https://github.com/WorkWithAfridi/ARIA/commit/0015c1d4a37801dc704a6f560b07f1a4e3fdbe82))
- **branding:** Clean font license whitespace ([e85d9bb](https://github.com/WorkWithAfridi/ARIA/commit/e85d9bb928cf818fbf9ec624ac31e7710df151ea))
- **branding:** Clean font license whitespace ([0255aaf](https://github.com/WorkWithAfridi/ARIA/commit/0255aafc4c4b0750e357feb5b956607fb6225a14))
- **branding:** Use the new app icon everywhere and show it rounded in the app ([2258f9a](https://github.com/WorkWithAfridi/ARIA/commit/2258f9a59e3bd8d6c74ec473441aa81eb80881e6))
- **license:** License Stillwave under GPL-3.0 and credit third-party work ([c0c495e](https://github.com/WorkWithAfridi/ARIA/commit/c0c495ed0d25c272abe0112ec34429f083266585))


