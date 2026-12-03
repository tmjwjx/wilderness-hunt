#import <AppKit/AppKit.h>
#import <Sparkle/Sparkle.h>
#import "gdextension_interface.h"

@interface HuntUpdateDelegate : NSObject <SPUUpdaterDelegate>
@property(nonatomic) BOOL available;
@property(nonatomic) BOOL safeToRestart;
@property(nonatomic, copy) void (^pendingInstall)(void);
@end

@implementation HuntUpdateDelegate
- (void)updater:(SPUUpdater *)updater didFindValidUpdate:(SUAppcastItem *)item {
    self.available = YES;
}
- (void)updaterDidNotFindUpdate:(SPUUpdater *)updater error:(NSError *)error {
    self.available = NO;
}
- (BOOL)updater:(SPUUpdater *)updater shouldPostponeRelaunchForUpdate:(SUAppcastItem *)item untilInvokingBlock:(void (^)(void))install {
    if (self.safeToRestart) return NO;
    self.pendingInstall = install;
    return YES;
}
@end

static SPUStandardUpdaterController *controller;
static HuntUpdateDelegate *delegate;
static GDExtensionInterfaceGetProcAddress api;
static GDExtensionClassLibraryPtr library;
static uintptr_t className;
static GDExtensionPtrDestructor destroyName, destroyString;
static GDExtensionVariantFromTypeConstructorFunc returnBool;
typedef enum { Start, Probe, Check, Available, Allow, Defer } Action;

static BOOL perform(Action action) {
    if (action == Start && !controller) {
        delegate = [HuntUpdateDelegate new];
        controller = [[SPUStandardUpdaterController alloc] initWithStartingUpdater:NO updaterDelegate:delegate userDriverDelegate:nil];
        NSError *error = nil;
        if (![controller.updater startUpdater:&error]) {
            NSLog(@"Wilderness Hunt updater: %@", error.localizedDescription);
            controller = nil;
            return NO;
        }
    }
    if (!controller) return NO;
    switch (action) {
        case Probe:
            if (controller.updater.canCheckForUpdates) [controller.updater checkForUpdateInformation];
            break;
        case Check:
            if (!delegate.safeToRestart) return NO;
            [controller checkForUpdates:nil];
            break;
        case Available: return delegate.available;
        case Allow:
            delegate.safeToRestart = YES;
            if (delegate.pendingInstall) {
                void (^install)(void) = delegate.pendingInstall;
                delegate.pendingInstall = nil;
                install();
            }
            break;
        case Defer: delegate.safeToRestart = NO; break;
        case Start: break;
    }
    return YES;
}

static void call(void *data, GDExtensionClassInstancePtr instance, const GDExtensionConstVariantPtr *args,
                 GDExtensionInt count, GDExtensionVariantPtr result, GDExtensionCallError *error) {
    error->error = count == 0 ? GDEXTENSION_CALL_OK : GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS;
    GDExtensionBool ok = count == 0 && perform((Action)(uintptr_t)data);
    returnBool(result, &ok);
}
static void ptrcall(void *data, GDExtensionClassInstancePtr instance, const GDExtensionConstTypePtr *args, GDExtensionTypePtr result) {
    *(GDExtensionBool *)result = perform((Action)(uintptr_t)data);
}
#define API(type, name) ((GDExtensionInterface##type)api(name))

static void initialize(void *unused, GDExtensionInitializationLevel level) {
    if (level != GDEXTENSION_INITIALIZATION_SCENE) return;
    GDExtensionInterfaceStringNameNewWithUtf8Chars name = API(StringNameNewWithUtf8Chars, "string_name_new_with_utf8_chars");
    GDExtensionInterfaceVariantGetPtrDestructor destructor = API(VariantGetPtrDestructor, "variant_get_ptr_destructor");
    destroyName = destructor(GDEXTENSION_VARIANT_TYPE_STRING_NAME);
    destroyString = destructor(GDEXTENSION_VARIANT_TYPE_STRING);
    returnBool = API(GetVariantFromTypeConstructor, "get_variant_from_type_constructor")(GDEXTENSION_VARIANT_TYPE_BOOL);
    uintptr_t parent, emptyName, emptyString;
    name(&className, "WildernessUpdater");
    name(&parent, "Object");
    name(&emptyName, "");
    API(StringNewWithUtf8Chars, "string_new_with_utf8_chars")(&emptyString, "");
    GDExtensionClassCreationInfo6 info = {.is_abstract = 1, .is_exposed = 1};
    API(ClassdbRegisterExtensionClass6, "classdb_register_extension_class6")(library, &className, &parent, &info);
    GDExtensionPropertyInfo ret = {.type = GDEXTENSION_VARIANT_TYPE_BOOL, .name = &emptyName, .class_name = &emptyName, .hint_string = &emptyString};
    const char *names[] = {"start", "probe", "check", "available", "allow_install", "defer_install"};
    for (uintptr_t action = Start; action <= Defer; action++) {
        uintptr_t method;
        name(&method, names[action]);
        GDExtensionClassMethodInfo meta = {.name = &method, .method_userdata = (void *)action, .call_func = call,
            .ptrcall_func = ptrcall, .method_flags = GDEXTENSION_METHOD_FLAG_STATIC | GDEXTENSION_METHOD_FLAG_NORMAL,
            .has_return_value = 1, .return_value_info = &ret};
        API(ClassdbRegisterExtensionClassMethod, "classdb_register_extension_class_method")(library, &className, &meta);
        destroyName(&method);
    }
    destroyName(&parent); destroyName(&emptyName); destroyString(&emptyString);
}
static void terminate(void *unused, GDExtensionInitializationLevel level) {
    if (level != GDEXTENSION_INITIALIZATION_SCENE) return;
    API(ClassdbUnregisterExtensionClass, "classdb_unregister_extension_class")(library, &className);
    destroyName(&className);
    controller = nil;
    delegate = nil;
}
GDExtensionBool hunt_updates_init(GDExtensionInterfaceGetProcAddress funcs, GDExtensionClassLibraryPtr lib, GDExtensionInitialization *init) {
    api = funcs; library = lib;
    init->minimum_initialization_level = GDEXTENSION_INITIALIZATION_SCENE;
    init->initialize = initialize;
    init->deinitialize = terminate;
    return 1;
}
