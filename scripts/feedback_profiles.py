"""The profiles of Nami's feedback document, read by feedback-build.py, the same generator as in
every DF. A profile holds what belongs to the product: its source and page, the registry of the
approved texts, where its version and its Italian texts are read (a reader of feedback-build.py and
a path), the install row, the icons and the header's title and devices. The first profile is the
one built without `--profile`."""
# Author: Rocco Casadei, a.k.a. Roccobot

PROFILES = {
    'mac': dict(
        project='Nami', source='docs/Feedback.md', output='publish/feedback.html',
        approved='docs/Labels-approved.json',
        # The version lives only in the Xcode project (Info.plist says $(MARKETING_VERSION)).
        version=('pbxproj', 'FlowVision.xcodeproj/project.pbxproj'),
        # The Italian texts: every string catalog (.xcstrings) of the app's sources.
        strings=('xcstrings', 'FlowVision'), strings_name='i cataloghi .xcstrings di FlowVision/',
        # Nami's versions are SemVer, as FlowVision's.
        semver_only=True,
        # The GitHub releases, signed and notarized.
        install=dict(text='Scarica Nami {version} da GitHub',
                     href='https://github.com/Roccobot/Nami/releases/latest'),
        # The app icon rendered by Icon Composer's ictool from FlowVision/Resources/AppIcon.icon,
        # renditions Default and Dark, 512px: it fills its file. Its title begins with an N, whose
        # ink starts as far into its box as the D of Difform's (feedback.css, .df-icon-snug); a
        # shadow on the dark theme only, as Difform's.
        icons=('assets/icon.png', 'assets/icon-dark.png'), icon_class='df-icon-snug df-icon-shadow',
        # The header's title: the app's name, and its platform as marks beside it: Apple's apple
        # and a laptop.
        title='Nami', platform='macOS', marks=['os-apple', 'device-laptop'],
        # The devices of the round, each with its key in the draft (`device` is schema 1's), its row
        # in the header and its field in the dialog. Nami runs on Apple Silicon only.
        devices_title='Il tuo Mac',
        devices=[dict(key='device', label='Mac', edit='device-edit-mac', aria='Modifica il Mac',
                      field='Modello e versione di macOS', example='Per esempio: MacBook Air M2, macOS 26')]),
}


# What feedback-interactive-check.py expects of each document, by the project its data name. The
# values repeat the profiles above on purpose, written apart: a check that read them from the
# profiles would agree with any mistake there.
CHECKS = {
    'Nami': dict(profile='mac', source='docs/Feedback.md', approved='docs/Labels-approved.json',
                 app_version=('pbxproj', 'FlowVision.xcodeproj/project.pbxproj'), semver_only=True,
                 page_title='DF Nami', edit='.device-edit-mac', ink=0.0118, devices=['Mac'],
                 install='Scarica Nami {version} da GitHub',
                 href='https://github.com/Roccobot/Nami/releases/latest'),
}
