import PhotoSiftCore

extension EditParams {
    /// The "Przed / po" view: temperature, tint, exposure, contrast, highlights, shadows and vibrance off; crop and straightening stay applied.
    var withoutLightAndColor: EditParams {
        var copy = self
        copy.temperature = 0
        copy.tint = 0
        copy.exposure = 0
        copy.highlights = 0
        copy.shadows = 0
        copy.contrast = 0
        copy.vibrance = 0
        return copy
    }
}
