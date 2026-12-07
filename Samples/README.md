Made-up emails for checking how well a model sorts mail. Files named `bad-` should be caught
and files named `ok-` should be kept.

```sh
cd Packages/CoincideCore
swift run coincide-check ../../Samples/*.eml
```

That uses Apple Intelligence. To use the model you set up in the app instead (and its key), point it at
Coincide's folder. Add `--fallback` to try the fallback model. Nothing is moved either way.

```sh
swift run coincide-check --settings ~/Library/Group\ Containers/<team>.com.apoorvdarshan.coincide/Coincide ../../Samples/*.eml
```
