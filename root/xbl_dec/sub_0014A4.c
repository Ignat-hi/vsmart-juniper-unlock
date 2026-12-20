unsigned __int64 __fastcall sub_14A4(__int64 a1, unsigned __int8 *a2)
{
  __int64 v3; // x19
  int v4; // w8

  if ( a2 == nullptr )
    return 0x8000000000000002uLL;
  v3 = (*((__int64 (__fastcall **)(void *, _QWORD, _UNKNOWN **))off_E2D0 + 40))(&unk_E0B8, 0, &off_E200);
  if ( v3 != 0 )
  {
    sub_5214(0x80000000LL, "VB: DeviceInit: Locate ASN1X509 failed!\n");
  }
  else
  {
    v4 = *a2;
    word_E1E0 = *a2 | (a2[1] << 8);
    if ( v4 != 0 )
    {
      dword_E158 = 1;
      sub_5214(0x80000000LL, "VB: DeviceInit: Device is unlocked! Skipping verification!\n");
    }
    else
    {
      dword_E158 = 0;
    }
    v3 = 0;
    byte_E1F0 = 1;
  }
  return v3;
}
