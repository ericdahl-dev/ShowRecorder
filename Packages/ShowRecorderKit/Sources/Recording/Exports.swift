// Take.json lives in its own target so the Show report can read it too; everything that imports Recording sees it.
@_exported import TakeFile
@_exported import Shows
// The meters and the appearance moved to ShowKit (SoundcheckPlayer #25); the app and the tests still see them here.
@_exported import Meters
@_exported import Appearance
