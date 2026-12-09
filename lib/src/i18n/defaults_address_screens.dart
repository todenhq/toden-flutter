// Fixed texts of the address screens (lib/src/screens/address).
//
// Not customisable: resolveText reads them as fixed defaults, and each other
// language takes their translation from its pack. Where the web SDK's catalogue
// (packages/sdk-react/src/i18n/groups) shows the same text, the key is its key.

const Map<String, String> kAddressScreenTexts = {
  // The edit-details sheet (address_details_sheet.dart,
  // address_area_fields.dart, address_detail_fields.dart).
  'address.details.hint.required':
      'Correct anything the map got wrong. Fields marked * are required.',
  'address.details.streetSection': 'Street and building',
  'address.details.number': 'Number',
  'address.details.number.placeholder': 'e.g. 11',
  'address.details.street': 'Street name',
  'address.details.street.placeholder': 'e.g. Awolowo Road',
  'address.details.unit': 'Unit',
  'address.details.unit.placeholder': 'e.g. Flat 4',
  'address.details.building': 'Building name',
  'address.details.building.placeholder': 'e.g. Sunrise Villa',
  'address.details.directions': 'Directions to this address',
  'address.details.directions.optional':
      'Directions to this address (optional)',
  'address.details.directions.business': 'Directions to the entrance',
  'address.details.directions.business.optional':
      'Directions to the entrance (optional)',
  'address.details.directions.placeholder':
      'e.g. black gate opposite the kiosk, second building after the junction',
  'address.details.areaSection': 'Area and region',
  'address.details.neighbourhood': 'Neighbourhood',
  'address.details.neighbourhood.placeholder': 'e.g. Idim Ita',
  'address.details.city': 'City',
  'address.details.city.placeholder': 'e.g. Calabar',
  'address.details.state': 'State',
  'address.details.state.placeholder': 'e.g. Cross River',
  'address.details.postcode': 'Area code',
  'address.details.postcode.placeholder': 'e.g. 540281',
  'address.details.country': 'Country',
  'address.details.country.hint': 'From your verification',

  // Search (address_search_field.dart, address_search_body.dart) and the
  // current-location row and map pill (address_location_row.dart).
  'address.search.label': 'Search your address',
  'address.search.placeholder':
      'Search your address, e.g. 12 Adeola Odeku Street',
  'address.search.button': 'Search',
  'address.search.noMatches':
      'No matches. Use your location or place the pin by hand.',
  'address.search.noMatches.basic':
      'No matches. Drag the map to place the pin instead.',
  'address.currentLocation.finding': 'Finding your location…',
  'address.currentLocation.moveLabel': 'Move the pin to my current location',
  'address.locate.finding': 'Finding you…',

  // The pin and its line (address_pin_summary.dart, address_review_band.dart,
  // address_label_decision.dart).
  'address.pin.noPin': 'No pin placed yet',
  'address.pin.detailsAdded.one': '{count} detail added',
  'address.pin.detailsAdded.other': '{count} details added',
  'address.line.pending': 'Finding the address…',
  'address.line.unavailable': 'No address found for this spot',
  'address.labelDecision.body':
      'Keep {label} as your address, or update it to match the new spot?',

  // The entrance photo (address_entrance_step.dart, address_photo_*.dart).
  'address.entrance.skipped':
      'No problem. A quick photo of the entrance works just as well.',
  'address.photo.hint.optional':
      'The gate, front door or the building itself. Optional.',
  'address.photo.formats': 'JPEG · PNG · WebP',
  'address.photo.uploading': 'Uploading photo…',
  'address.photo.added': 'Entrance photo added',
  'address.photo.badge': 'Entrance photo',
  'address.photo.replace': 'Replace',
  'address.photo.remove': 'Remove',
  'address.photo.removeLabel': 'Remove photo',
  'address.photo.error.type': 'Please upload a photo (JPEG, PNG or WebP).',
  'address.photo.error.tooLarge': 'Photo is too large (max 5 MB).',
  'address.photo.error.read': 'Could not read that photo. Please try another.',
  'address.photo.error.upload':
      'Upload failed. Please check your connection and try again.',

  // The review card (address_review_card.dart, address_review_band.dart).
  'address.review.noPin': 'No pin placed',
  'address.review.editPin': 'Edit the pinned location',
  'address.review.directions': '“{directions}”',
};
