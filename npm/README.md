# coincide-mail

Installs [Coincide](https://coincide.dev), an open-source AI spam filter for Apple Mail.

```sh
npm install -g coincide-mail
```

This downloads the signed, notarized Mac app from GitHub Releases, checks it against a checksum
shipped in this package, and copies it to Applications. Then open Mail, choose
**Mail > Settings > Extensions** and select **Coincide**.

```sh
coincide-mail            # open the app
coincide-mail update     # install the version this package ships
coincide-mail uninstall  # remove the app
```

Requires macOS 26 or later. Source: https://github.com/apoorvdarshan/coincide
