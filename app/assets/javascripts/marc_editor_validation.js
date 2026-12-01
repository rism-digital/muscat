var warningList = [];
var hasNewWarnings = false;

const SIMPLE_RULE_MAP = {
	"required": { presence: true },
	"mandatory": { mandatory: true },
	"check_group": { check_group: true },
	"validate_588_siglum": { validate_588_siglum: true },
	"validate_edtf": { validate_edtf: true },
	"validate_031_dups": { validate_031_dups: true },
	"validate_031_sequence": { validate_031_sequence: true },
	"validate_240m": { validate_240m: true },
	"validate_url": { validate_url: true },
	"not_record_id": {not_record_id: true},
	"validate_calendar": {"validate_calendar": true},
	"validate_person_name": {"validate_person_name": true},
	"validate_person_dates": {"validate_person_dates": true},
	"validate_024": {"validate_024": true},
	"handcrafted_warning": {"handcrafted_warning": true}
}

const MARC_024_RULES = {
	BNF: {
		pattern: /^ark:\/12148\/cb/,
		messageKey: "validation.validate_024_bnf"
	},
	WKP: {
		pattern: /^Q/,
		messageKey: "validation.validate_024_wikidata"
	}
}

const PARAMETRIC_RULES = [
	"required_if",
	"begins_with",
	"must_contain",
	"must_be_different",
	"gnd_warn_default"
]

const RECORD_TYPES = {
  unspecified: 0,
  collection: 1,
  source: 2,
  edition_content: 3,
  libretto_source: 4,
  libretto_edition: 5,
  theoretica_source: 6,
  theoretica_edition: 7,
  edition: 8,
  libretto_edition_content: 9,
  theoretica_edition_content: 10,
  composite_volume: 11,
  inventory: 12,
  inventory_edition: 13
};

function isManuscript(recordType) {
  return (
    recordType === RECORD_TYPES.collection ||
    recordType === RECORD_TYPES.libretto_source ||
    recordType === RECORD_TYPES.theoretica_source ||
    recordType === RECORD_TYPES.source || 
	recordType === RECORD_TYPES.inventory ||
	recordType === RECORD_TYPES.composite_volume
  );
}

function marc_validate_has_warnings() {
	return hasNewWarnings;
}

function marc_validate_reset_warnings() {
	warningList = [];
	hasNewWarnings = false;
}

function marc_validate_force_evaluate_warnings() {
	hasNewWarnings = false;
}

function marc_validate_add_warnings(element) {
	hasNewWarnings = true;
	if ($.inArray(element, warningList) == -1)
		warningList.push(element);
}

function marc_validate_hide_warnings() {
	for (var warn in warningList) {
		var element = warningList[warn];
		var target = $(element).data("warning-target");
		if (target)
			_marc_validate_unhighlight(target, "warning", "");

		var label = $(element).data("warning-label");
		if (label)
			$(label).remove();

		$(element).removeData("warning-target warning-label");
	}
}

function marc_validate_show_warnings() {
	for (var warn in warningList) {
		var element = warningList[warn];
		var target = marc_validate_warning_target(element);
		$(element).data("warning-target", target);
		_marc_validate_highlight(target, "warning", "");
		
		var message = $(element).data('message') || I18n.t('validation.warning_message');

		var label = $( "<label>" )
		.attr( "id", element.name + "-warning" )
		.addClass("warning")
		.html(message);
		label.insertAfter(target);
		$(element).data("warning-label", label[0]);
	}
}

function marc_validate_warning_target(element) {
	element = marc_editor_validate_expand_placeholder(element);

	if (element.type === "hidden") {
		var toplevel_li = $(element).parents("li");
		var autocomplete = $("input[data-autocomplete]", toplevel_li).first();
		if (autocomplete.length)
			return autocomplete[0];
	}

	return element;
}

function _marc_validate_highlight( element, errorClass, validClass ) {
	
	// See if this is in a placeholder.
	// If it is, create a new tag and add the error
	// to that tag, not the hidden placelohder
	element = marc_editor_validate_expand_placeholder(element);
	
	if ( element.type === "radio" ) {
		this.findByName( element.name ).addClass( errorClass ).removeClass( validClass );
	} else if ( element.type === "hidden" ) {
		// Alert! an autocomplete?
		
		// havigate up to the <li> and down to the autocomplete elem
		var toplevel_li = $(element).parents("li");
		var ac = $("input[data-autocomplete]", toplevel_li);
		
		if (ac) {
			ac.addClass( errorClass ).removeClass( validClass );
		} else {
			console.warn("Tried to higlight a hidden object with no autocomplete.")
		}
	} else if ( element.type === "checkbox" ) {
		var label = $("#" + element.name + "-label");
		label.addClass(errorClass).removeClass( validClass );
	} else {
		$( element ).addClass( errorClass ).removeClass( validClass );
	}
	
	// Open up the group if it was collapsed
	var group = $(element).parents(".tag_content_collapsable");
	if ($(group).css("display") == "none") {
		var toplevel = $(element).parents(".tag_container");
		var button = $("a[data-header-button='toggle']", toplevel);
		tag_header_toggle($(button));
	}
	
	// Highlight the group in the sidebar
	var panel = $(element).parents(".tab_panel");
	var item_name = panel.attr("name");
	var menu_item = $('a[data-scroll-target="' + item_name+ '"]');
	menu_item.addClass(errorClass);
	
	// Keep a reference of the error'd items
	// in the sidebar element. We use this to
	// unhighlight it after
	var errors = menu_item.data("error-counter");
	if (errors == undefined) {
		errors = [];
	}
	
	if ($.inArray(element.name, errors) == -1)
		errors.push(element.name);
	
	menu_item.data("error-counter", errors);
}

function _marc_validate_unhighlight( element, errorClass, validClass ) {
	if ( element.type === "radio" ) {
		this.findByName( element.name ).removeClass( errorClass ).addClass( validClass );
	} else if ( element.type === "hidden" ) {
		// Alert! an autocomplete?
		
		// havigate up to the <li> and down to the autocomplete elem
		var toplevel_li = $(element).parents("li");
		var ac = $("input[data-autocomplete]", toplevel_li);
		
		if (ac) {
			ac.removeClass( errorClass ).addClass( validClass );
		} else {
			console.warn("Tried to un-higlight a hidden object with no autocomplete.")
		}
	} else if ( element.type === "checkbox" ) {
		var label = $("#" + element.name + "-label");
		label.addClass(validClass).removeClass( errorClass );
	} else {
		
		$( element ).removeClass( errorClass ).addClass( validClass );
	}

	// unHighlight the group in the sidebar
	// The sidebar element contains a data elem
	// with a list of the items with errors in that
	// group. If the items are validated and valid
	// we remove them from this list. When no
	// items remain, we can remove the error
	// class from the sidebar group
	var panel = $(element).parents(".tab_panel");
	var item_name = panel.attr("name");
	var menu_item = $('a[data-scroll-target="' + item_name+ '"]');
	var errors = menu_item.data("error-counter");
	if (errors != undefined) {
		
		if (!$(element).hasClass(errorClass) && $.inArray(element.name, errors) >= 0) {
			errors.splice( $.inArray(element.name, errors), 1 );
			menu_item.data("error-counter", errors);
		}
		
		if (errors.length == 0)
			menu_item.removeClass(errorClass);
	}
}

function marc_validate_031_duplicates(value, element, param) {
  const $elem = $(element);
  // This is the current 031 that triggered the event
  const $current031 = $elem.closest('.tag_toplevel_container[data-tag="031"]');

  const get = ($scope, sf) =>
    $scope.find(':input[data-tag="031"][data-subfield="' + sf + '"]')
      .first().val()?.toString().trim() || '';

  // Build tuple for the current 031
  const a = get($current031, 'a');
  const b = get($current031, 'b');
  const c = get($current031, 'c');
  const currentTuple = [a, b, c].join('.');

  // Technically this should not happen,
  // since a required_if should be present
  // We don't want to trap this two times
  if (!(a && b && c)) return true;

  // Collect tuples for all *other* 031 blocks
  const otherTuples = $('.tag_toplevel_container[data-tag="031"]').filter(function () {
    return this !== $current031.get(0); // Skip the current one!
  }).map(function () {
    const $scope = $(this);
    const ta = get($scope, 'a');
    const tb = get($scope, 'b');
    const tc = get($scope, 'c');
    return (ta && tb && tc) ? [ta, tb, tc].join('.') : null;
  }).get().filter(Boolean);

  // We will flah THIS 031 as duplicate
  // When the validation gets to the other(s), it will
  // also flag those.
  const isDuplicate = otherTuples.includes(currentTuple);

  return !isDuplicate;
}

function marc_parse_031_number($scope) {
  const values = ['a', 'b', 'c'].map(function (subfield) {
    return $scope.find(':input[data-tag="031"][data-subfield="' + subfield + '"]')
      .first().val()?.toString().trim() || '';
  });

  if (values.some(function (value) { return value === ''; })) {
    return { complete: false, numbers: null };
  }
  if (values.some(function (value) { return !/^\d+$/.test(value); })) {
    return { complete: true, numbers: null };
  }

  const numbers = values.map(Number);
  return {
    complete: true,
    numbers: numbers.every(function (number) { return number > 0; }) ? numbers : null
  };
}

function marc_validate_031_sequence(value, element, param) {
  const $incipits = $('.tag_toplevel_container[data-tag="031"]');
  const $current = $(element).closest('.tag_toplevel_container[data-tag="031"]');
  const currentIndex = $incipits.index($current);
  const currentNumber = marc_parse_031_number($current);

  // Missing subfields are handled by the existing required/incomplete check.
  if (!currentNumber.complete || currentIndex < 0) return true;
  if (!currentNumber.numbers) return false;

  const current = currentNumber.numbers;
  if (currentIndex === 0) return current[0] === 1 && current[1] === 1 && current[2] === 1;

  const previousNumber = marc_parse_031_number($incipits.eq(currentIndex - 1));
  if (!previousNumber.complete || !previousNumber.numbers) return true;

  const previous = previousNumber.numbers;

  return (
    (current[0] === previous[0] && current[1] === previous[1] && current[2] === previous[2] + 1) ||
    (current[0] === previous[0] && current[1] === previous[1] + 1 && current[2] === 1) ||
    (current[0] === previous[0] + 1 && current[1] === 1 && current[2] === 1)
  );
}

function marc_validate_begins_with(value, element, param) {
	if (!value)
		return true;

	return value.startsWith(param);
}

// #1616 implement a pattern matching
function marc_validate_must_contain(value, element, param) {
	if (!value)
		return true;

	return value.includes(param);
}

// This is for GND to altert users if they touch stuff that should not be touched
function marc_validate_gnd_warn_default(value, element, param) {
	if (!value.includes(param)) {
		marc_validate_add_warnings(element);
		return true;
	}
	return true;
}

function marc_validate_edtf(value, element, param) {
	let result = false;
	
	// We can have empty values!
	if (value == null || value === "")
		return true;

	try {
		const p = edtf(value);
		result = true;
	} catch(err) {}

	return result;
}

function marc_validate_calendar(value, element, param){
	if (value == null || value === "")
		return true;

	if (/julian|gregorian|ju|gr/i.test(value)) {
		return false;
	}

	return true;
}

function marc_validate_person_name(value, element, param) {
	const pattern = /^\s*[^,]+,\s*[^,]+\s*$/;

	if (value != "" && !pattern.test(value)) {
		$(element).data('message', I18n.t("validation.validate_person_name"));
		marc_validate_add_warnings(element);
	}
	
	return true;
}

const LifeDatesValidator = (() => {
  const YEAR = String.raw`\d{1,4}`;
  const YEAR_SUFFIX = String.raw`(?:a|p|c)?`;
  const CENTURY = String.raw`\d{1,2}\.sc`;
  const PART = String.raw`(?:${YEAR}${YEAR_SUFFIX}|${CENTURY})`;

  const REGEX = new RegExp(
    String.raw`^(?:${PART}(?:\*|\+)?|${PART}-${PART}|\d{1,2}\/\d{1,2})$`
  );

  function valid(value) {
    if (value == null) return false;
    return REGEX.test(String(value).trim());
  }

  return { valid };
})();

function marc_validate_person_dates(value, element, param) {
	if (value === "")
		return true;

	return LifeDatesValidator.valid(value);
}

function marc_validate_not_record_id(value, element, param) {
	const record_id = $('#id').val();
	const isDifferent = String(record_id) !== String(value);

	if (String(value) === "")
		return true;

	return isDifferent;
}

// Credit: https://uibakery.io/regex-library/url
function marc_validate_url(value, element, param) {
	var httpRegex = /^https?:\/\/(?:www\.)?[-a-zA-Z0-9@:%._\+~#=]{1,256}\.[a-zA-Z0-9()]{1,6}\b(?:[-a-zA-Z0-9()@:%_\+.,;~#?&\/=!$'*\[\]]*)$/;

	if (value === "")
		return true;

	try {
		const u = new URL(String(value));
		return u.protocol === "http:" || u.protocol === "https:";
	} catch {
		return false;
	}

	//let sanit = value.replace(/\u00A0/g, " ").trim();
	//return httpRegex.test(sanit);
}

function marc_validate_588_siglum(value, element, param) {
	const siglumPattern = /\b[A-Z]{1,3}-[\p{L}\p{M}]+(?=\s|$)/gu;
	if (!value)
		return true;

	return siglumPattern.test(value);
}

function marc_validate_240m(value, element) {
	const scoring = value == null ? "" : String(value);
	const presenceValid = marc_validate_presence(scoring, element);
	if (!presenceValid || scoring.trim() === "")
		return presenceValid;

	const commas = scoring.match(/,/g) || [];
	const outsideParentheses = scoring.replace(/\([^()]*\)/g, "");
	const lowerCaseXInParentheses = /\([^)]*x[^)]*(?:\)|$)/.test(scoring);
	const incorrectlyCapitalizedCoro = (scoring.match(/\bcoro\b/gi) || [])
		.some(word => word !== "Coro");

	return !(
		/(^|\S)\(/.test(scoring) ||
		lowerCaseXInParentheses ||
		incorrectlyCapitalizedCoro ||
		/,(?! )/.test(scoring) ||
		commas.length > 3 ||
		scoring.includes("/") ||
		/\b\d+\b/.test(outsideParentheses)
	);
}

// This is the simplest validator
// It checks that a value is present
// but only in partially filled forms
function marc_validate_presence(value, element, param, force_warn=false) {
	var others = false;
		
	// havigate up to the <li> and down to the hidden elem
	var toplevel = $(element).parents(".tag_toplevel_container");
	$('.serialize_marc', toplevel).each(function() {
		if ($(this).val()) {
			others = true;
		}
	});
	
	var validate_level = $(element).data("validate-level");
	if (force_warn) {
		validate_level = "warning";
	}

	if (value.trim() == "") {
		// There are other values in the form
		// it is mandatory that this field is filled
		if (others) {
			if (validate_level == "warning") {
				marc_validate_add_warnings(element);
				return true;
			}
			return false;
		}
		else if (validate_level == "warning") {
			marc_validate_add_warnings(element);
	    }
		// if all the other fields are empty
		// the form will not be serialized
		// so validation should pass
		return true;
	}
	
	// Value is present
	return true;
}

// Mandatory fields differ from the "required" as
// the mandatory ones never should be blank; a source
// cannot saved if the field is blank. a "required" field
// in required ONLY IN THE SAME TAG. I.e. if the whole
// TAG is empty it validates, but will not validate if you
// do not fill the required value. Example is 852 institution:
// you cannot insert Ms. No if you do not insert the sigla.
// But if Sigla AND Ms. No are empty, the form is transmitted
// Mandatory ones on the other hand will fail if the whole
// tag is empty: i.e. 650 needs *always* to be there.
function marc_validate_mandatory(value, element) {
	var validate_level = $(element).data("validate-level");

/*
 * This disabled block of code is used to validate
 * mandatory fields only one. Is part of a bigger
 * task to make mandatory fields work with groups
 */
 /*
	var tag = $(element).data("tag");
	var subfield = $(element).data("subfield");

	t = $(".validate_" + tag + "_" + subfield);

	found = false;
	t.each(function() {
		var elem =  $(this);
		console.log(elem.val());
		var placeholders = $(elem).parents(".tag_placeholders");

		if (placeholders.length == 0) {
			if (elem.val() != "") {
				//console.log(elem.val());
				found = true;
			}
		}

		if (found)
			return false;
	});

	if (found)
		return true;
*/

	if (value.trim() == "") {
		if (validate_level == "warning") {
			marc_validate_add_warnings(element);
			return true;
		} else {
			return false;
		}
	}
	
	// Value is present
	return true;
}

// This is kinda lazily copied from required_if
function marc_validate_must_be_different(value, element, param) {
	var dep_tag = param[0];
	var dep_subtag = param[1];
	
	var valid = true;
	var tag = $(element).data("tag");
	var toplevel;
	
	// Skip empty values
	if (value.trim() === "")
		return true;

	if (tag == dep_tag) {
		toplevel = $(element).parents(".tag_toplevel_container");
	} else {
		toplevel = $("#marc_editor_panel");
	}
	
	var selector;
	if (dep_subtag == "control") {
		selector = '.serialize_marc[data-tag=' + dep_tag + ']';
	} else {
		selector = '.serialize_marc[data-tag=' + dep_tag + '][data-subfield=' + dep_subtag + ']';
	}

	$(selector, toplevel).each(function() {
		if ($(this).val().trim() === "")
			return;

		if ($(this).val().trim() === value.trim()) {
			valid = false;
		}
	});

	return valid;
}

// This is the function to parse the params for required_if
function parseRequiredIfParams(params) {
  const allowedOptionKeys = new Set(["unless_val", "except", "only"]);

  const result = {
    dep_tag: null,
    dep_subtag: null,
    options: {
      unless_val: null,
      except: null,
      only: null
    },
    has: {
      unless_val: false,
      except: false,
      only: false
    }
  };

  for (let i = 0; i < params.length; i++) {
    const current = params[i];

    if (/^\d+$/.test(current)) {
      if (result.dep_tag === null) {
        result.dep_tag = current;
        result.dep_subtag = params[i + 1] ?? null;
        i += 1;
        continue;
      }
    }

    if (allowedOptionKeys.has(current)) {
      result.options[current] = params[i + 1] ?? null;
      result.has[current] = true;
      i += 1;
    }
  }

  if (result.dep_tag === null || result.dep_subtag === null) {
    throw new Error("Missing dep_tag/dep_subtag entry");
  }

  return result;
}


/**
 * Validates that the current field is required depending on the presence
 * and values of other MARC fields.
 *
 * Behavior:
 * - Looks for all fields matching a given tag/subtag (dep_tag, dep_subtag).
 * - If the current field has a value, validation always passes.
 * - If the current field is empty:
 *     - It is considered valid only if ALL matching dependent fields are:
 *         - empty, or
 *         - equal to a specified exempt value (e.g. "[s.n.]").
 *     - If ANY matching dependent field is non-empty and not equal to the
 *       exempt value, validation fails (the current field becomes required).
 *
 * Additional notes:
 * - When validating within the same tag, the search is scoped to that tag instance;
 *   otherwise, the entire editor is searched.
 * - The "unless_val" parameter allows defining a special value that bypasses
 *   the requirement (e.g. skip requirement if another field contains "[s.n.]").
 
 * For example:
 * - required_if:
 *   "260": "b"
 *   "unless_val": "[s.n.]"
 *
 * The current field is required if any 260$b subfield has a non-empty
 * value, except when all such values are "[s.n.]". If 260$b is either
 * empty or only contains "[s.n.]", the requirement is not enforced.
 */
function marc_validate_required_if(value, element, param) {
	// Note! We can validate just one of the required_if fields

	const params = parseRequiredIfParams(param)
	const recordType = Number($("#record_type").val());

	// Skip manuscripts if so configured	
	if (params.has.except && params.options.except === "manuscript" && isManuscript(recordType))
		return true;

	var dep_tag = params.dep_tag;
	var dep_subtag = params.dep_subtag;
	
	var current_val = (value || "").trim();
	var valid = true;
	var current_tag = $(element).data("tag");
	var current_subtag = $(element).data("subfield");
	var toplevel;

	// There is a catch: if the dependency is in the same tag
	// as us, search inside this tag, else
	// find the first one in the whole tree
	if (current_tag == dep_tag) {
		toplevel = $(element).parents(".tag_toplevel_container");
	} else {
		toplevel = $("#marc_editor_panel");
	}
	
	// .serialize_marc selects all fields,
	// even if they are in a placeholder.
	// This permits us to show the missing fields
	// in hidden tags that are entirely missing
	// from the editing page at the moment of
	// verification.
	var dep_selector;
	if (dep_subtag == "control") {
		dep_selector = '.serialize_marc[data-tag="' + dep_tag + '"]';
	} else {
		dep_selector = '.serialize_marc[data-tag="' + dep_tag + '"][data-subfield="' + dep_subtag + '"]';
	}

	// First check whether the dependency actually makes
	// this field required. If no matching dependency field
	// is filled, or if all filled dependency fields are exempt,
	// then this field is valid even if empty.
	var required = false;
	$(dep_selector, toplevel).each(function() {
		const other_val = ($(this).val() || "").trim();

		if (other_val !== "") {
			if (!(params.has.unless_val && other_val === params.options.unless_val)) {
				required = true;
				return false;
			}
		}
	});

	// If the dependency is not active, this field is not required
	if (!required) {
		return true;
	}

	// If this very field is filled, then we are fine
	if (current_val !== "") {
		return true;
	}

	// Check whether another copy of the current field satisfies the rule.
	// For a same-tag dependency, only copies in this tag occurrence count.
	// For a dependency on another tag, preserve the existing "at least one
	// required" behavior across repeated occurrences in the editor.
	var same_selector;
	if (current_subtag) {
		same_selector = '.serialize_marc[data-tag="' + current_tag + '"][data-subfield="' + current_subtag + '"]';
	} else {
		same_selector = '.serialize_marc[data-tag="' + current_tag + '"]';
	}

	var same_field_scope = current_tag == dep_tag ? toplevel : $("#marc_editor_panel");
	var has_any_filled = false;
	$(same_selector, same_field_scope).each(function() {
		const same_val = ($(this).val() || "").trim();

		if (same_val !== "") {
			has_any_filled = true;
			return false;
		}
	});

	valid = has_any_filled;
	return valid;
}

function marc_024_source(element) {
	return $.trim(
		$(element)
			.closest(".tag_toplevel_container")
			.find('[data-tag="024"][data-subfield="2"]')
			.val() || ""
	);
}

function marc_validate_024(value, element, param) {
	var aVal = $.trim(value || "");
	var sf2Val = marc_024_source(element);

	// If either is empty, no validation here
	// let the "required" rule get mad
	if (aVal === "" || sf2Val === "") {
		return true;
	}

	var rule = MARC_024_RULES[sf2Val];
	if (rule) {
		return rule.pattern.test(aVal);
	}

	// IDs from other sources must not begin with http
	return !/^http/i.test(aVal);
}

function marc_validate_024_message(params, element) {
	var sf2Val = marc_024_source(element);
	var rule = MARC_024_RULES[sf2Val];

	if (rule) {
		return I18n.t(rule.messageKey);
	}

	return I18n.t("validation.validate_024");
}

function marc_handcrafted_warning(value, element, param) {
   // if (value == null || value.trim() === "") {
   //     marc_validate_add_warnings(element);
    //}

	marc_validate_presence(value, element, param, true);


    return true;
}

// #1622, the first group cannot be "Additional printed material"
function marc_validate_check_group(value, element, param) {

	var my_dt = $(element).parents(".inner_group_dt");

	// Are we the first group in the list?
	if ($(my_dt).is('.toplevel_group_dl .inner_group_dt:first-child')) {
		if (value === "Additional printed material")
			return false;
	}

	return true;
}

function marc_validate_new_creation(value, element) {
	if ($(element).data("check") == true) {
		if (element.checked == false) {
			return false;
		}
	}
	return true;
}

function marc_editor_create_parameters(rule_name, rule_contents) {
	// To make life simpler, required_if configuration passes
	// a hash:
	//  required_if:
    //      "031": "a"
	// Versus this mess here for an array with the same stuff:
	//  required_if:
	//       - "031"
	//       - "a"
	// We can make hashes work easily, but then the
	// error message is messed up since the jquery validation
	// plugin is kinda hardcoded to only get an array of parameters
    // So we accept the hash, and then convert it to an array.
	// We also only consider the FIRST pair, so no cheating like
	// this:
	//  required_if:
    //      "031": "a"
	//      "032": "b"
	// But other params can be passed to the validator
	//  required_if:
    //      "031": "a"
	//      "unless_val": "[s.n.]"
	// It will not work in any case as it needs a different
	// implementation of the validator
    if (rule_contents instanceof Object) {
    	const entries = Object.entries(rule_contents);

        if (entries.length > 0) {
            // Flatten the array so we can have multilple values
            rule_contents = entries.flat(1)
        } else {
			// Let it die if the configuration in wrong+
            throw new Error(`Please check the configuration for rule ${rule_name}`);
        }
    }

	// Return a neat hash
	return { [rule_name]: rule_contents }
}

function marc_editor_parse_any_of_rule(element_class, rule_name, rule_contents) {
	let combined_rule = {};
	for (const sub_rule_id in rule_contents) {
		let sub_rule = rule_contents[sub_rule_id]

		if (SIMPLE_RULE_MAP[sub_rule]) {
			combined_rule = { ...combined_rule, ...SIMPLE_RULE_MAP[sub_rule] };
		} else if (sub_rule instanceof Object) {
			const sub_rule_name = Object.keys(sub_rule)[0];
			const sub_rule_contents = sub_rule[sub_rule_name]; // This is the parameter to the rule
			const rule_def = marc_editor_create_parameters(sub_rule_name, sub_rule_contents)
			combined_rule = { ...combined_rule, ...rule_def };
		} else {
			console.warn(`Unknown sub-rule ${sub_rule} in ${rule_name}`);
		}
	}
	$.validator.addClassRules(element_class, combined_rule);
}

function marc_editor_parse_validation_rule(element_class, rule_name, rule_contents) {
	if (rule_name === "any_of") {
		marc_editor_parse_any_of_rule(element_class, rule_name, rule_contents)
	} else if (PARAMETRIC_RULES.includes(rule_name)) {
		$.validator.addClassRules(element_class, marc_editor_create_parameters(rule_name, rule_contents));
	} else {
		console.warn(`Unknown advanced validation type: ${rule_name}`);
	}
}

function marc_editor_validate_advanced_rule(element_class, rules) {
	for (const rule_name in rules) {
		const rule_contents = rules[rule_name];
		marc_editor_parse_validation_rule(element_class, rule_name, rule_contents);
	}
}

function add_simple_rules(element_class, rule_name) {
	if (SIMPLE_RULE_MAP[rule_name])
		$.validator.addClassRules(element_class, SIMPLE_RULE_MAP[rule_name]);
	else
		console.warn("Unknown rule " + rule_name)
}

function marc_editor_validate_className(tag, subtag) {
	return "validate_" + tag + "_" + subtag;
}

function marc_editor_validate_expand_placeholder(element) {
	// Are we in a placeholder?	
	var placeholders = $(element).parents(".tag_placeholders");
	
	var toplevel = $(element).parents(".tag_group");
	var tags = $(".marc_editor_tag_block", toplevel).children();
	
	// We are in a placeholder and there are no shown tags
	if (placeholders.length > 0 && tags.length == 0) {
		new_dt = tag_header_add_from_empty($(element), true);
		
		new_elements = $("[data-subfield=" + $(element).data("subfield") + "]", new_dt);

		if (new_elements.length > 0) {
			return new_elements[0];
		} else {
			console.warn("Could not find newly created element");
			return element;
		}
		
	} else {
		return element;
	}
}

function marc_editor_init_validation(form, validation_conf) {
	$(form).validate({
		// disable automagic callbacks for now
		onfocusout: false,
		onkeyup: false,
		onclick: false,

		// Skip validation in placeholders
		// When a tag is copied, the placeholder is left there
		// So we have these cases:
		// * placeholder for a mandatory tag:
		//   - if a marc_editor_tag_block exists for that tag (somebody filled it in), skip the placeholder
		//   - if no tag exist, run validation on the placeholder and expand it
		// * placeholder for a mandatory tag in a group
		//   in this case see if the mandatory tag in a marc_editor_tag_block exists also in other groups
		//   and run validation on that or expand the placeholder
		ignore: function(index, element) {
			
			// First see if we are in a placeholder for a group
			var group_placeholders = $(element).parents(".group_placeholders");
			if (group_placeholders.length > 0) {
				// the tab_panel contains all the placeholders + the active groups
				var toplevel = $(element).parents(".tab_panel");
				// Navigate all the groups and find a marc_editor_tag_block with our tag
				// There can be more than one, we just need > 0
				var tags = $(".marc_editor_tag_block[data-tag=" + $(element).data("tag") + "]", toplevel).children();

				// One marc_editor_tag_block exists, so do not expand the placeholder to show an error
				if (tags.length > 0)
					return true;
			}

			// Now see if we are in a placeholder block
			var placeholders = $(element).parents(".tag_placeholders");
			// Placeholders are always after the tag we are validating
			// so we can just jump up to the tag group
			var toplevel = $(element).parents(".tag_group");
			// and down to the marc_editor_tag_block as there is only one
			var tags = $(".marc_editor_tag_block", toplevel).children();

			// We are inside a placeholder, and our neigbour tag_group
			// contains a marc_editor_tag_block, we will run validation there
			// and we can skip this placeholder.
			// In case there is only the placeholder if the tag is mandatory
			// the placeholder will be expanded to show a "missing tag" error
			if (placeholders.length > 0 && tags.length > 0) {
				return true;
			}
			
			// Other case: in tags that can be edited or new
			// we have a duplicate entry that is not shown
			// a .tag_containter data-function [new, edit]
			// if we are in such container and hidden, skip
			var containers = $(element).parents(".tag_container");
			if (containers.length > 0) {
				var cont = containers[0];
				if ($(cont).data("function") != undefined) {
					if ($(cont).css('display') == "none") {
						console.log("Skip hidden element with data-function " + $(cont).data("function"));
						return true;
					}

				}
			}
			
			// Lastly, skip any inputs created by DIVA
			// which is shown in the Holdings editor
			if ($(element).hasClass("diva-input")) {
				return true;
			}

			return false;
		},
		highlight: function( element, errorClass, validClass ) {
			_marc_validate_highlight(element, errorClass, validClass);
		},
		unhighlight: function( element, errorClass, validClass ) {
			_marc_validate_unhighlight(element, errorClass, validClass);
		},
		errorPlacement: function(error, element) {
			// Autocomplete: if the input is a hidden type
			if (element.is(':input') && element.prop("type") == "hidden") {
				// Show the message under the textbox
				// in autocompletes it is always after the hidden field
				error.insertAfter( element.next() );
			} else {
				error.insertAfter( element );
			}
		}
	});
	

	// Add validator methods
	$.validator.addMethod("presence", marc_validate_presence, I18n.t("validation.missing_message"));
	$.validator.addMethod("mandatory", marc_validate_mandatory, I18n.t("validation.missing_message"));

	$.validator.addMethod("required_if",		marc_validate_required_if,		$.validator.format(I18n.t("validation.required_if_message")));
	$.validator.addMethod("begins_with",		marc_validate_begins_with, 		$.validator.format(I18n.t("validation.begins_with_message")));
	$.validator.addMethod("check_group",		marc_validate_check_group,		$.validator.format(I18n.t("validation.check_group_message")));
	$.validator.addMethod("must_contain",		marc_validate_must_contain,		$.validator.format(I18n.t("validation.must_contain_message")));
	$.validator.addMethod("validate_588_siglum",marc_validate_588_siglum,		$.validator.format(I18n.t("validation.validate_588_siglum")));
	$.validator.addMethod("validate_edtf",		marc_validate_edtf,				$.validator.format(I18n.t("validation.validate_edtf")));	
	$.validator.addMethod("validate_031_dups", 	marc_validate_031_duplicates,	$.validator.format(I18n.t("validation.validate_031_dups")));
	$.validator.addMethod("validate_031_sequence", marc_validate_031_sequence,	$.validator.format(I18n.t("validation.validate_031_sequence")));
	$.validator.addMethod("validate_240m", marc_validate_240m,						I18n.t("validation.validate_240m"));
	$.validator.addMethod("must_be_different", 	marc_validate_must_be_different,$.validator.format(I18n.t("validation.must_be_different_message")));
	$.validator.addMethod("not_record_id", 	   	marc_validate_not_record_id,	$.validator.format(I18n.t("validation.not_record_id")));	
	$.validator.addMethod("gnd_warn_default", 	marc_validate_gnd_warn_default,	$.validator.format(I18n.t("validation.gnd_warn_default_message")));
	$.validator.addMethod("validate_url", 		marc_validate_url,				$.validator.format(I18n.t("validation.validate_url")));
	$.validator.addMethod("validate_calendar", 	marc_validate_calendar,			$.validator.format(I18n.t("validation.validate_calendar")));
	$.validator.addMethod("validate_person_name", 	marc_validate_person_name,	$.validator.format(I18n.t("validation.validate_person_name")));
	$.validator.addMethod("validate_person_dates", 	marc_validate_person_dates,	$.validator.format(I18n.t("validation.validate_person_dates")));
	$.validator.addMethod("validate_024", 		marc_validate_024,				marc_validate_024_message);
	$.validator.addMethod("handcrafted_warning", 	marc_handcrafted_warning,	$.validator.format(I18n.t("validation.handcrafted_warning")));

	// New creation: this is not configurable, it is used to make sure the
	// "confirm create new" checkbox is selected for new items
	$.validator.addMethod("new_creation", marc_validate_new_creation, "");
	$.validator.addClassRules("creation_checkbox", { new_creation: true });

	for (var key in validation_conf) {
		
		var tag_conf = validation_conf[key]["tags"]
		
		for (var subtag_key in tag_conf) {
			var subtag = tag_conf[subtag_key];
			var element_class = marc_editor_validate_className(key, subtag_key);
			
			if (typeof subtag === "string") {
				var str_parts = subtag.split(",");
				// by convention: required, warning
				// the rule name is always the first
				add_simple_rules(element_class, str_parts[0])
			} else if (subtag instanceof Object) {
				// More complex dataype
				marc_editor_validate_advanced_rule(element_class, subtag);
			} else {
				console.warn("Unknown validation type: " + subtag);
			}
		}
	}
	
}
