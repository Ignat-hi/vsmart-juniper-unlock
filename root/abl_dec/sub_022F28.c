__int64 sub_22F28()
{
  __int64 v0; // x0
  __int64 v1; // x19
  __int64 v2; // x0
  void (__fastcall *v3)(void *, __int64, _QWORD); // x8
  __int64 v4; // x0
  char v5; // w0
  __int64 v6; // x0

  if ( (byte_6B310 & 1) == 0 )
  {
    v0 = sub_17E98(0);
    if ( v0 != 0 )
    {
      v1 = v0;
      if ( (unsigned __int8)sub_286C4(v0) != 0 && (unsigned __int8)sub_286F0(0x80000000LL) != 0 )
        sub_2824C(0x80000000LL, "Unable to Read Device Info: %r\n", v1);
      return v1;
    }
    byte_6B310 = 1;
  }
  v2 = sub_42970(&unk_6A978, "ANDROID-BOOT!", 13);
  if ( v2 == 0 )
    return 0;
  if ( (unsigned __int8)sub_286C4(v2) != 0 && (unsigned __int8)sub_286F0(0x80000000LL) != 0 )
    sub_2824C(0x80000000LL, "Device Magic does not match\n");
  (*((void (__fastcall **)(void *, __int64, _QWORD))off_6B330 + 45))(&unk_6A978, 2456, 0);
  (*((void (__fastcall **)(void *, const char *, __int64))off_6B330 + 44))(&unk_6A978, "ANDROID-BOOT!", 13);
  v3 = *((void (__fastcall **)(void *, __int64, _QWORD))off_6B330 + 45);
  dword_6AA0C = 0;
  v3(&unk_6B210, 256, 0);
  v4 = (*((__int64 (__fastcall **)(void *, __int64, _QWORD))off_6B330 + 45))(&unk_6AA10, 2048, 0);
  v5 = sub_18630(v4);
  byte_6A987 = 0;
  byte_6A985 = v5 == 0;
  byte_6A986 = v5 == 0;
  byte_6AA08 = 1;
  v6 = sub_17E98(1);
  v1 = v6;
  if ( v6 != 0 && (unsigned __int8)sub_286C4(v6) != 0 && (unsigned __int8)sub_286F0(0x80000000LL) != 0 )
    sub_2824C(0x80000000LL, "Unable to Write Device Info: %r\n", v1);
  return v1;
}
