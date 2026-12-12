// Select the HID configuration of the 0583:a021 USB gamepad before SDL scans.
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOCFPlugIn.h>
#include <IOKit/IOKitLib.h>
#include <IOKit/usb/IOUSBLib.h>

int sigma_prepare_usb_gamepad(void) {
    int vendor_id = 0x0583;
    int product_id = 0xa021;
    CFNumberRef vendor = CFNumberCreate(kCFAllocatorDefault, kCFNumberIntType, &vendor_id);
    CFNumberRef product = CFNumberCreate(kCFAllocatorDefault, kCFNumberIntType, &product_id);
    if (vendor == NULL || product == NULL) {
        if (vendor != NULL) CFRelease(vendor);
        if (product != NULL) CFRelease(product);
        return 0;
    }

    CFMutableDictionaryRef matching = IOServiceMatching(kIOUSBDeviceClassName);
    if (matching == NULL) {
        CFRelease(vendor);
        CFRelease(product);
        return 0;
    }
    CFDictionarySetValue(matching, CFSTR(kUSBVendorID), vendor);
    CFDictionarySetValue(matching, CFSTR(kUSBProductID), product);
    CFRelease(vendor);
    CFRelease(product);

    io_service_t service = IOServiceGetMatchingService(kIOMainPortDefault, matching);
    if (service == IO_OBJECT_NULL) return 0;

    IOCFPlugInInterface **plugin = NULL;
    SInt32 score = 0;
    kern_return_t result = IOCreatePlugInInterfaceForService(
        service, kIOUSBDeviceUserClientTypeID, kIOCFPlugInInterfaceID, &plugin, &score);
    IOObjectRelease(service);
    if (result != kIOReturnSuccess || plugin == NULL) return 0;

    IOUSBDeviceInterface **device = NULL;
    HRESULT query = (*plugin)->QueryInterface(
        plugin, CFUUIDGetUUIDBytes(kIOUSBDeviceInterfaceID), (LPVOID *)&device);
    (*plugin)->Release(plugin);
    if (query != S_OK || device == NULL) return 0;

    result = (*device)->USBDeviceOpen(device);
    if (result == kIOReturnSuccess) {
        IOUSBConfigurationDescriptorPtr descriptor = NULL;
        result = (*device)->GetConfigurationDescriptorPtr(device, 0, &descriptor);
        if (result == kIOReturnSuccess && descriptor != NULL)
            result = (*device)->SetConfiguration(device, descriptor->bConfigurationValue);
        (*device)->USBDeviceClose(device);
    }
    (*device)->Release(device);
    return result == kIOReturnSuccess;
}
