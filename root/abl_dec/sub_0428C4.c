__int64 __fastcall sub_428C4(__int64 a1, unsigned __int64 a2)
{
  __int64 v4; // x0
  __int64 v5; // x0
  __int64 v6; // x0
  __int64 v7; // x1
  __int64 v8; // x2
  __int64 v10; // [xsp+20h] [xbp-28h]

  v10 = qword_571A8;
  v4 = sub_28568(a1);
  if ( (_BYTE)v4 != 0 && a1 == 0 && a2 != 0 )
    v4 = sub_28594(
           "/home/vsmart/qb10_8815/workspace/JUNIPER_OPEN/android/bootable/bootloader/edk2/ArmPkg/Library/BaseMemoryLibSt"
           "m/ZeroMemWrapper.c",
           49,
           "!(Buffer == ((void *) 0) && Length > 0)");
  v5 = sub_28568(v4);
  if ( (_BYTE)v5 != 0 && -a1 < a2 )
    v5 = sub_28594(
           "/home/vsmart/qb10_8815/workspace/JUNIPER_OPEN/android/bootable/bootloader/edk2/ArmPkg/Library/BaseMemoryLibSt"
           "m/ZeroMemWrapper.c",
           50,
           "Length <= (0xFFFFFFFFFFFFFFFFULL - (UINTN)Buffer + 1)");
  if ( qword_571A8 == v10 )
  {
    if ( a2 < 8 || (a1 & 7) != 0 )
      JUMPOUT(0x430A4);
    JUMPOUT(0x43084);
  }
  v6 = sub_D774(v5);
  return sub_42970(v6, v7, v8);
}
