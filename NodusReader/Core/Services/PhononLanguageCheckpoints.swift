// SPDX-License-Identifier: AGPL-3.0-only
import Foundation

/// Phonon 40M checkpoints that speak one language, one per language Gradium trained
/// (CC BY-NC 4.0, gated). Pinned to a revision, with the size and SHA-256 of every file, and
/// converted on the device like Spanish. The voices are public (gradium/phonon-voices).
extension PhononOnDeviceConversion {
    static let singleLanguage: [Spec] = [
        Spec(
            modelID: "phonon-40m-fr",
            repository: "gradium/phonon-40m-fr",
            revision: "dfb11c3a9bf695b4276d3fa6a79c99030e96813e",
            checkpointFiles: [
                RemoteFile(path: "config.json", bytes: 4_241,
                           sha256: "5915619c48c42faac1c5cb3d1526d1d90a18d21422addfd10db1c811a1466bb5"),
                RemoteFile(path: "tokenizer.json", bytes: 277_749,
                           sha256: "a5e8c6060bf927ed367314f21355148fdf4acff6fadb94e49c86bc7182449433"),
                RemoteFile(path: "model.safetensors", bytes: 121_713_400,
                           sha256: "c756ccff23a765efb9493cffe981ebaec5a87046db7deb596b520bbc90c3b0ab")
            ],
            voiceLanguages: ["fr"]
        ),
        Spec(
            modelID: "phonon-40m-de",
            repository: "gradium/phonon-40m-de",
            revision: "4af226d8b0db2edc9d192378e044afa60a0477fb",
            checkpointFiles: [
                RemoteFile(path: "config.json", bytes: 4_241,
                           sha256: "5457abb7d5987381d1ddf839dfacdac7f3b66f03703e425b69fc0e5cf18730f9"),
                RemoteFile(path: "tokenizer.json", bytes: 278_111,
                           sha256: "cfb2f0f21ec5a7e43549a73545af2c9a383fa931a24bad9f476aa10f4af9475f"),
                RemoteFile(path: "model.safetensors", bytes: 121_713_400,
                           sha256: "19677e88d6d9c8923bc0c6b4a7a0dca4ce02040665efb2badd3210dd535bc6a9")
            ],
            voiceLanguages: ["de"]
        ),
        Spec(
            modelID: "phonon-40m-pt",
            repository: "gradium/phonon-40m-pt",
            revision: "79a6c2e2e67ff2ea2ea65dbe206ac11f07e631ce",
            checkpointFiles: [
                RemoteFile(path: "config.json", bytes: 4_634,
                           sha256: "010ea22cfd3857492587e8e73d4f94d01b410b6d3ce4b3245751086d527bb287"),
                RemoteFile(path: "tokenizer.json", bytes: 279_034,
                           sha256: "3621ef39ec37357fbcf6b90cc138332917a05680c51a464a59e17570618cb306"),
                RemoteFile(path: "model.safetensors", bytes: 121_713_400,
                           sha256: "0476ffceef72755956bc11f47c9f4defe5c5e1b77abb45c6d6e060034dbbf4d8")
            ],
            voiceLanguages: ["pt"]
        ),
        Spec(
            modelID: "phonon-40m-it",
            repository: "gradium/phonon-40m-it",
            revision: "bfa2cc2b9d434d2f9a8ffd2f44bccb39350f27aa",
            checkpointFiles: [
                RemoteFile(path: "config.json", bytes: 4_241,
                           sha256: "5cb3833b32139c902815ae3673afdba2f5c5a5d4b2ce79a9240275664bab3c39"),
                RemoteFile(path: "tokenizer.json", bytes: 278_330,
                           sha256: "91d9ff6dbd9fcf95edac08103b705daed91c63f7b274e9d92efbf8bbf96fd707"),
                RemoteFile(path: "model.safetensors", bytes: 121_713_400,
                           sha256: "a745ce986b4c6a5c65a48f9f7d78f3ab909e12964787d8c2f91ca2c7d0899ba7")
            ],
            voiceLanguages: ["it"]
        ),
        Spec(
            modelID: "phonon-40m-nl",
            repository: "gradium/phonon-40m-nl",
            revision: "27a534c826221d7edb2a947d17ee94c994f54f04",
            checkpointFiles: [
                RemoteFile(path: "config.json", bytes: 4_241,
                           sha256: "0383c82aa3a78fdef52139dae55ea63150da3f09fc52f0fa52cb3b66de740026"),
                RemoteFile(path: "tokenizer.json", bytes: 277_918,
                           sha256: "8a2c0be76c0f651bdb25f82ecd2c1c6f3fdc5d529fcd724dab1c87967f628ea6"),
                RemoteFile(path: "model.safetensors", bytes: 121_713_400,
                           sha256: "533a53d8e32177272be86508cec466d7ece293788df379b9ed56565fabf8c3ec")
            ],
            voiceLanguages: ["nl"]
        ),
        Spec(
            modelID: "phonon-40m-pl",
            repository: "gradium/phonon-40m-pl",
            revision: "99b316961fc43dc50cae1161a291956330f6410a",
            checkpointFiles: [
                RemoteFile(path: "config.json", bytes: 4_241,
                           sha256: "d8c948528579632a10f8906bd44d5c9db3394d52a574ef2e32f7cbdc920659e6"),
                RemoteFile(path: "tokenizer.json", bytes: 278_753,
                           sha256: "0def7218c0ff5cfeacacb756007e321221147fc07a984cb3b83e5607d6f8bff8"),
                RemoteFile(path: "model.safetensors", bytes: 121_713_400,
                           sha256: "43e48b4c3dbf5754f90a22550999fb6648a0c19446628d81397c076df1cdabcc")
            ],
            voiceLanguages: ["pl"]
        ),
        Spec(
            modelID: "phonon-40m-sv",
            repository: "gradium/phonon-40m-sv",
            revision: "c99fded77b0d8626d7090353700a30c22c17bb0e",
            checkpointFiles: [
                RemoteFile(path: "config.json", bytes: 4_241,
                           sha256: "d339433a2bc290fa04b5fe9aab234a212bb4d1f73716e633f501315262d170de"),
                RemoteFile(path: "tokenizer.json", bytes: 278_374,
                           sha256: "745289630cf815bf934e4fc714223521fc1e3ac24fa5a65eb0f27fc1c6679785"),
                RemoteFile(path: "model.safetensors", bytes: 121_713_400,
                           sha256: "dacfdbede1867be3989b1739aab0b13915f16b335dcefc1a13803087aae15f59")
            ],
            voiceLanguages: ["sv"]
        ),
        Spec(
            modelID: "phonon-40m-no",
            repository: "gradium/phonon-40m-no",
            revision: "f104b8e900adb7355f35f15d999db51de194b68d",
            checkpointFiles: [
                RemoteFile(path: "config.json", bytes: 4_240,
                           sha256: "73b6f4a51d46255f1a1fe19e6ddc06c958a7e72259b0866d34c95ca74a85ff78"),
                RemoteFile(path: "tokenizer.json", bytes: 278_225,
                           sha256: "ec3fbaba82f9267043547e8a4cb7cd93492897f01e571f7e2f5ffe1fef577ca7"),
                RemoteFile(path: "model.safetensors", bytes: 121_713_400,
                           sha256: "e40c081c80a97afe267dfee7a238143ab595e49508ee712cc4e95660bd83e9e5")
            ],
            voiceLanguages: ["no"]
        ),
        Spec(
            modelID: "phonon-40m-fi",
            repository: "gradium/phonon-40m-fi",
            revision: "ff48985411b20717c71632695857095294987f8f",
            checkpointFiles: [
                RemoteFile(path: "config.json", bytes: 4_241,
                           sha256: "d9d3aa9b565f624a2afcae8d5f93a282675c88cca6f1af7abfdb82b0d5f7f4d1"),
                RemoteFile(path: "tokenizer.json", bytes: 278_854,
                           sha256: "b9febedf1f18a9235022c91c088feceff98aaae37b886f86055ddbe0cfbaeed3"),
                RemoteFile(path: "model.safetensors", bytes: 121_713_400,
                           sha256: "c6d242e8084c56b00209d86a510ed8e99ba588533029a7f0ba680cf320b0f5dd")
            ],
            voiceLanguages: ["fi"]
        ),
        Spec(
            modelID: "phonon-40m-ar",
            repository: "gradium/phonon-40m-ar",
            revision: "4f52961f3d54c357184dda81d5dd50868b581fb5",
            checkpointFiles: [
                RemoteFile(path: "config.json", bytes: 4_241,
                           sha256: "45fde111d1b399b00ff73436b11b00cf0f7a9ee72d3ed5964ee5968eb16ec22c"),
                RemoteFile(path: "tokenizer.json", bytes: 285_221,
                           sha256: "971bee545fecee3bdd96d542117c1bccab7bb2951684763d40b5beb450732845"),
                RemoteFile(path: "model.safetensors", bytes: 121_713_400,
                           sha256: "97a5a65df2fe7ea74b6613ea9b6ac73c8e6df37c462ff39d7961bf095110f37d")
            ],
            voiceLanguages: ["ar"]
        ),
        Spec(
            modelID: "phonon-40m-hi",
            repository: "gradium/phonon-40m-hi",
            revision: "e183586d644ac7bcc624a6403fa37b4d320a5b04",
            checkpointFiles: [
                RemoteFile(path: "config.json", bytes: 4_241,
                           sha256: "af04904d98dc68b36d1239f941f4fddad25b6cacd36c67d8eb5cfcc0304940f0"),
                RemoteFile(path: "tokenizer.json", bytes: 295_103,
                           sha256: "170b9dc2fcf92087bf56ee11d7a0e44bb33e7df6cce9ba3b0c37befe086dff40"),
                RemoteFile(path: "model.safetensors", bytes: 121_713_400,
                           sha256: "1a7229f4bbb14cddc91738aaf33b0fd53eece94a6fba8399d8e9726379c3d1cc")
            ],
            voiceLanguages: ["hi"]
        ),
        Spec(
            modelID: "phonon-40m-ja",
            repository: "gradium/phonon-40m-ja",
            revision: "d2ed5e71c62c70cb15ec4204ed0b321a6165256e",
            checkpointFiles: [
                RemoteFile(path: "config.json", bytes: 4_241,
                           sha256: "2db046c0a9a3b26d2ae5af9617e320de81c36830b7425a87c41740cf469e1f5b"),
                RemoteFile(path: "tokenizer.json", bytes: 274_199,
                           sha256: "18334bd0b8ab349a903ceb3159e647eb65b4aa25fa5e6d6fb26764d8ffab8d77"),
                RemoteFile(path: "model.safetensors", bytes: 121_713_400,
                           sha256: "7942792fbd3fd7e1f291e84a2b6fd503ab83f4e3f941de55391a4961f55c2987")
            ],
            voiceLanguages: ["ja"]
        ),
        Spec(
            modelID: "phonon-40m-ko",
            repository: "gradium/phonon-40m-ko",
            revision: "20c9f3a7eafa84c1cf0edbd91133dee6f9b650d2",
            checkpointFiles: [
                RemoteFile(path: "config.json", bytes: 4_241,
                           sha256: "1828163e7db99f6f3ad287aa3c56296e6abcfe521a1031cd4bf974505c19163e"),
                RemoteFile(path: "tokenizer.json", bytes: 276_637,
                           sha256: "d3fe07052b5b7c798011e086a3e39a964689782adef4198aad783e30ef383ac8"),
                RemoteFile(path: "model.safetensors", bytes: 121_713_400,
                           sha256: "32f6a9bab78e1c0134b0f3c9d64803a5a750178da176591911bdebb7fc05e902")
            ],
            voiceLanguages: ["ko"]
        )
    ]

    /// Voices for the languages that only have their own checkpoint. The Multilingual one
    /// does not speak them.
    static let singleLanguageVoices: [PhononVoiceFile] = [
        PhononVoiceFile(name: "Giulia", file: "voices/63hMklyfBFgOe0Im.safetensors", language: "it-IT", gender: .female, bytes: 256136, sha256: "35883a600139dd2af12590bdf11679934583ce5ce9a51056fa7cbd0d1d1c28b8"),
        PhononVoiceFile(name: "Martina", file: "voices/WBWFrHMTL955tQO7.safetensors", language: "it-IT", gender: .female, bytes: 256136, sha256: "28e80e293c5009b48ca1ebdfa42085a9cd73dbf904683cd5850f6a8349b140df"),
        PhononVoiceFile(name: "Francesca", file: "voices/1QupXFbRKqU8ni74.safetensors", language: "it-IT", gender: .female, bytes: 256136, sha256: "3a5cc951d8efad5101223c1f328c6165f5eff0d1d434089ab14eded10931463d"),
        PhononVoiceFile(name: "Luca", file: "voices/BxI28qurKTzagdm8.safetensors", language: "it-IT", gender: .male, bytes: 256136, sha256: "6d4cb42e7a8ad5fa057aa3e5e8806b550bfafeedd6a04b4342acf87071c9ef4c"),
        PhononVoiceFile(name: "Matteo", file: "voices/7P5WbpIP4WLo1Py8.safetensors", language: "it-IT", gender: .male, bytes: 256136, sha256: "a6046ea4d5953c33e34d8fdd02ee914c128b57078e511ff014e02af24b5b9e21"),
        PhononVoiceFile(name: "Corrado", file: "voices/G6wDuPnpBxf1NQIz.safetensors", language: "it-IT", gender: .male, bytes: 256136, sha256: "5732cf99ba1a954c58dadadba17530ce238927dc7bd5212aab9d8e36d7870b60"),
        PhononVoiceFile(name: "Ingrid", file: "voices/TMGTBijOEMQhDd6x.safetensors", language: "nl-NL", gender: .female, bytes: 256136, sha256: "e8c1da0228eda6156c78af6538d70a5a79d3160e2af59a37eb45c5800aa07172"),
        PhononVoiceFile(name: "Eva", file: "voices/xHb5UQPRvbzBPuhX.safetensors", language: "nl-NL", gender: .female, bytes: 256136, sha256: "ff59d8de823ea712e3af050198d42bfdcee3c9065d90ca675d5059124c0a2191"),
        PhononVoiceFile(name: "Annemiek", file: "voices/lrAO0rYsFwoBIdpH.safetensors", language: "nl-NL", gender: .female, bytes: 256136, sha256: "04081809a59fdab459d49fc4f830fdb2584b07e93ce0569b3460063b89b4c3c6"),
        PhononVoiceFile(name: "Thijs", file: "voices/VsPYagmioRP34WvJ.safetensors", language: "nl-NL", gender: .male, bytes: 256136, sha256: "211b5b4fa9536a3461ddb5e93665e17c3708dfe4a1a12ebbe5bab74c9fd31f07"),
        PhononVoiceFile(name: "Rutger", file: "voices/7PHhi7FbtTtc6KqE.safetensors", language: "nl-NL", gender: .male, bytes: 256136, sha256: "c7846b8a16a74d52c2c40a8ec5a1293e24d6912650ce77305fbf876cfafa24fa"),
        PhononVoiceFile(name: "Maarten", file: "voices/bdMubAaVnuVJ9YoF.safetensors", language: "nl-NL", gender: .male, bytes: 256136, sha256: "7a6324fb60d7d40ff6e03dd64205a16a218e06db4dd1a1d4a2cf73f74c4d76c2"),
        PhononVoiceFile(name: "Karolina", file: "voices/AdkkAibS2NuBXIoo.safetensors", language: "pl-PL", gender: .female, bytes: 256136, sha256: "bd8d51c3be84eea18fadde3f7d83ab6253de81c87504177b355bec85e13f2f3d"),
        PhononVoiceFile(name: "Marta", file: "voices/wzz1LszeW9kOSsYy.safetensors", language: "pl-PL", gender: .female, bytes: 256136, sha256: "51c84773282b8282f6e8662e1fc43e87d9c4611f205e0a0306eca12e5ce7577b"),
        PhononVoiceFile(name: "Natalia", file: "voices/3cGDqxECSIwbbKst.safetensors", language: "pl-PL", gender: .female, bytes: 256136, sha256: "b6355b62993cdf4ef7ae8edfcafd1c177a94631bfebc2403f7ddb78a2734c4f6"),
        PhononVoiceFile(name: "Paweł", file: "voices/HRhovt10DHZWtLT9.safetensors", language: "pl-PL", gender: .male, bytes: 256136, sha256: "c332b6975eb6038ef5e93037f91ef4d8af530a3ac8bda8a1057aafb5b5865da5"),
        PhononVoiceFile(name: "Łukasz", file: "voices/0Pak5sD3E4uyVSpb.safetensors", language: "pl-PL", gender: .male, bytes: 256136, sha256: "05ee2d3e67b08ac442519e5486594adb22b47f2d69d7e52903b436139378ae99"),
        PhononVoiceFile(name: "Michał", file: "voices/1JsurIoznDCTSXrT.safetensors", language: "pl-PL", gender: .male, bytes: 256136, sha256: "e38677041ebdb247506ee894ffe5efe445e0065debe30421954ca1608a8d9937"),
        PhononVoiceFile(name: "Mattias", file: "voices/PiP1wSh70Cudzh8r.safetensors", language: "sv-SE", gender: .male, bytes: 256136, sha256: "2fcabf61d39b6f2374289d35181253539c09d5ed630b9364a32fb6cd68a4cfc0"),
        PhononVoiceFile(name: "Gustav", file: "voices/Ziz51z9s7PXM52FN.safetensors", language: "sv-SE", gender: .male, bytes: 256136, sha256: "b0ae29bd07bf0f954014c430af44b1962103cb4b65c212458c636a6a856ae1c1"),
        PhononVoiceFile(name: "Fredrik", file: "voices/h3eV32E3eQhK6fq7.safetensors", language: "sv-SE", gender: .male, bytes: 256136, sha256: "c4d2b80cf4f6191b22eaf00d127d94ec550c1a2c9b60046cb68c6ecc96c8972d"),
        PhononVoiceFile(name: "Lovisa", file: "voices/P8ikEI8UDKhWxyEN.safetensors", language: "sv-SE", gender: .female, bytes: 256136, sha256: "3cfef6afcbcf7b5b9c28468dbaab700347550e9761736f0e6490a322c4779aad"),
        PhononVoiceFile(name: "Maja", file: "voices/q7ZenNgV6r3XSqGz.safetensors", language: "sv-SE", gender: .female, bytes: 256136, sha256: "0f53dd5169015601a96983ea96f9afec78860a3e844c42c7728501beefa7fb29"),
        PhononVoiceFile(name: "Saga", file: "voices/FYQOG9zCxVD3xpaD.safetensors", language: "sv-SE", gender: .female, bytes: 256136, sha256: "20894d771219870a1609e7367e75f1e8a3c4db738eadbccee295fa65d54fda7e"),
        PhononVoiceFile(name: "Hanne", file: "voices/TpKpxbBelOMORwqI.safetensors", language: "no-NO", gender: .female, bytes: 256136, sha256: "dbf76013e6346267cad854e81f127fb7f404827835bb6fb4ed08e9bb7230e3a6"),
        PhononVoiceFile(name: "Marte", file: "voices/SiKWGHafDxoBjXeT.safetensors", language: "no-NO", gender: .female, bytes: 256136, sha256: "0ae6323d2efd611a1e04f5ed8635e4c8262fac809402c5e767dc35b62ecf652c"),
        PhononVoiceFile(name: "Eirik", file: "voices/6xtZodQeUOVgDiC9.safetensors", language: "no-NO", gender: .male, bytes: 256136, sha256: "58601595757eab7d9e4b15d4e8f0c77ecd6c5f1db23e71d277dc4ae3a369d705"),
        PhononVoiceFile(name: "Morten", file: "voices/Zmp54cW7BVIYDY3P.safetensors", language: "no-NO", gender: .male, bytes: 256136, sha256: "6251b70a74add25e6259b39d6976696df5665f29428f01c2363f120e01be6fcd"),
        PhononVoiceFile(name: "Kjetil", file: "voices/43ZbaUGrnA3H4fWf.safetensors", language: "no-NO", gender: .male, bytes: 256136, sha256: "d3633ef69b757006aed087984f7f67d6b533951a74b8607253457ac5631a0da2"),
        PhononVoiceFile(name: "Emmi", file: "voices/gfk9VOQEKFfIIUez.safetensors", language: "fi-FI", gender: .female, bytes: 256136, sha256: "07866ea371a5799aa3096a3338bd36a166c75af7ee9363bf40b76385e6edd82b"),
        PhononVoiceFile(name: "Aino", file: "voices/GaFJ6DaiBtM9Q0ur.safetensors", language: "fi-FI", gender: .female, bytes: 256136, sha256: "af4570a89e2c813aade6032a88307bbb59421a9bf4624483fd7cd022985b0bff"),
        PhononVoiceFile(name: "Sami", file: "voices/NdveHDEwQSnuPmlA.safetensors", language: "fi-FI", gender: .male, bytes: 256136, sha256: "f44472c9c9a037c4ccb07c6ec3087db837c4999fc75e25f9670c9d773ed41146"),
        PhononVoiceFile(name: "Petri", file: "voices/FNNORZdLMmuYp91E.safetensors", language: "fi-FI", gender: .male, bytes: 256136, sha256: "a829bcc381af9700486d13a55f94d84121cce186658f83f9f728fb98f3226f95"),
        PhononVoiceFile(name: "Juha", file: "voices/CcbGTEi5TjGqfxy8.safetensors", language: "fi-FI", gender: .male, bytes: 256136, sha256: "52f8324afc82fb801dc868ea6381ed154668fabbd0af7c8a46e3cfd19c5652ff"),
        PhononVoiceFile(name: "Asma", file: "voices/RX79B6PN2qWr6sGA.safetensors", language: "ar", gender: .female, bytes: 256136, sha256: "79dc9413db6aa977d0afb20a836f6ac411a200432372a8296f36de9f8d6c60b3"),
        PhononVoiceFile(name: "Zainab", file: "voices/PUoFLcuDs7uLLVcB.safetensors", language: "ar", gender: .female, bytes: 256136, sha256: "d2b827316eb59fd58692d02fbd365ea9c6a32ca47eda4a2b065395e67bdb74e1"),
        PhononVoiceFile(name: "Tala", file: "voices/ZNlfF1JSkEzvVvzA.safetensors", language: "ar", gender: .female, bytes: 256136, sha256: "1ed830baa227bdfe8746f99f1340884750f806a99d8db4a4e9bc6218e70ea69c"),
        PhononVoiceFile(name: "Ammar", file: "voices/tXOcU3EZ6Iigoooy.safetensors", language: "ar", gender: .male, bytes: 256136, sha256: "17dd0f5fb8e877759bb7cdce83eaa6fead38cd3e212e1af8844384026efe74ca"),
        PhononVoiceFile(name: "Bilal", file: "voices/mEJ34ERFCMzvH7hM.safetensors", language: "ar", gender: .male, bytes: 256136, sha256: "e91dd1848ebc6d4d961cddd542bd953d2fd8a23fda7749ace0aedc94982a9881"),
        PhononVoiceFile(name: "Suhaib", file: "voices/wqZDmYnNtlsuBaDn.safetensors", language: "ar", gender: .male, bytes: 256136, sha256: "55a41a846b5710a8fdc494db066fde70c925e690155bdd9d449e6987559fe91e"),
        PhononVoiceFile(name: "Neha", file: "voices/SQgpIzX5a9SGAWKG.safetensors", language: "hi-IN", gender: .female, bytes: 256136, sha256: "739dbd35afca366cec87b9da4ab6393426f145d49682e0c0585eff90f9c7cea0"),
        PhononVoiceFile(name: "Priya", file: "voices/jFWJL3QSYTW93PXP.safetensors", language: "hi-IN", gender: .female, bytes: 256136, sha256: "c2716c4eaafb40cb4746e655d9ca1b685314741920f78d708688a6a6e3e3ae89"),
        PhononVoiceFile(name: "Shreya", file: "voices/kZLaGesrIKfpKwyV.safetensors", language: "hi-IN", gender: .female, bytes: 256136, sha256: "8f7ffc3bc7c4c924cf93b857cec09eebb7a263c92ca03a32aa666d3d739183ab"),
        PhononVoiceFile(name: "Siddharth", file: "voices/Rvx7upiOiOQ1q1mC.safetensors", language: "hi-IN", gender: .male, bytes: 256136, sha256: "220bfa27601395abafcc9fa789688a1e912100cab1a9058b9fd61f8561bd0840"),
        PhononVoiceFile(name: "Aditya", file: "voices/jVVCNYgum8HHwQ3e.safetensors", language: "hi-IN", gender: .male, bytes: 256136, sha256: "6991094afbad4fbbe82237bbc348546add4808f6c5293163a9beab1754d8d910"),
        PhononVoiceFile(name: "Rahul", file: "voices/PvPzJDkSRwW4LuQK.safetensors", language: "hi-IN", gender: .male, bytes: 256136, sha256: "aeea984ba50a98b0cefd22b87b6375c525c6e1b82cb367c65966258975cc01d7"),
        PhononVoiceFile(name: "Yui", file: "voices/hbEXKABK1hUi4NQZ.safetensors", language: "ja-JP", gender: .female, bytes: 256136, sha256: "a1eb138d593925579ae0d72484f50b376164d9990c912b914f50b04f4f6cf581"),
        PhononVoiceFile(name: "Rina", file: "voices/NzvUwgIwDOX0yHRH.safetensors", language: "ja-JP", gender: .female, bytes: 256136, sha256: "7f2cfeac5cced888b5a43c225c33a300056d9cdb6cffc012d8687fa123cdf48e"),
        PhononVoiceFile(name: "Haruka", file: "voices/DKEh7gWf5QisCWB8.safetensors", language: "ja-JP", gender: .female, bytes: 256136, sha256: "7d106cef03774548a452842ad8a593999bd6ab48e2f0a04cb762900d31723efe"),
        PhononVoiceFile(name: "Kenji", file: "voices/P9Jm4SxNHyfNo00n.safetensors", language: "ja-JP", gender: .male, bytes: 256136, sha256: "a0e97d64f9557d972f611252434cacb48699b5352a6e3b490d691c933fa0a690"),
        PhononVoiceFile(name: "Takumi", file: "voices/X4bPnlXBXoWuBrEY.safetensors", language: "ja-JP", gender: .male, bytes: 256136, sha256: "e941485dc47e9c275b0fef6f82735d0e5861abc093a57484b1b02598ff075ba8"),
        PhononVoiceFile(name: "Haruto", file: "voices/oTELpIPLXz0V1T0X.safetensors", language: "ja-JP", gender: .male, bytes: 256136, sha256: "de4b23da9fa46f71ad2cd07cdf6d10d23b147fb209736f2b7acb38d139ce5600"),
        PhononVoiceFile(name: "Yerin", file: "voices/m53CDWnTOObw46D8.safetensors", language: "ko-KR", gender: .female, bytes: 256136, sha256: "121018344214b41e4e63d735a552361840563daa22b21df15f0dbea37b2fb2f5"),
        PhononVoiceFile(name: "Mijin", file: "voices/H0WjBRkRqKpzxPh5.safetensors", language: "ko-KR", gender: .female, bytes: 256136, sha256: "fae08711fd93687a31d147d067290bbf70441ddee7965890719e52789b86cca7"),
        PhononVoiceFile(name: "Hyesun", file: "voices/HCTEsoihszkrGi2w.safetensors", language: "ko-KR", gender: .female, bytes: 256136, sha256: "ef8f1925605ed803ba4cd587719bed622d1fbd0788e85ef2331e8d24c2baae52"),
        PhononVoiceFile(name: "Hyunwoo", file: "voices/6IV9sp4Tw1mEQxLL.safetensors", language: "ko-KR", gender: .male, bytes: 256136, sha256: "62f7a751031d73296b89bad57a141d75822346a71df32dc43914415357a0da06"),
        PhononVoiceFile(name: "Jinwoo", file: "voices/aQtjZAz2UFAnBlsT.safetensors", language: "ko-KR", gender: .male, bytes: 256136, sha256: "68eb5a34cbc4da73ea71438a5887d79294afca87cd90b62f788764b2989640eb"),
        PhononVoiceFile(name: "Kyungmin", file: "voices/QXVwBfAKlTCQJyrp.safetensors", language: "ko-KR", gender: .male, bytes: 256136, sha256: "aef6f9c52503a4bef77beac0154ef88ca6829643eecb931e9a92482280826a2f")
    ]
}
