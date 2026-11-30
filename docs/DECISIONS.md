# Design decisions

### Run the model on the phone, not on a server
Photos are checked before they leave the device, there is no inference server to pay for, and the check works without a connection. The cost is that a modified app could skip it, so a server-side re-check is on the roadmap.

### EfficientNetB0
Small enough for phones (4.4 MB after dynamic-range quantisation) and strong with transfer learning on a dataset of about 15,000 images.

### Fail closed
If the model cannot run, the ad is not posted. Treating an error as "real" would let anyone bypass the check by breaking it.

### One suspicious photo blocks the ad
A listing is only as honest as its least honest photo. The agent is told which image failed and can replace it.

### Keep a human in the loop
Passing the AI check does not publish an ad. The admin sees the photos, the AI score and the payment slip together, then decides.

### Sort on the device
Queries filter on one field and sort in the app, so a fresh Firebase project works without creating composite indexes.

### Remove duplicates before reporting results
434 of the 1,309 real test photos also appear, exactly or nearly, in the training or validation data. They are excluded from the reported metrics.
